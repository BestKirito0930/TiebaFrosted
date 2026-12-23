import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cookie_vault.dart';
import 'local_db.dart';

/// 会话、多账号、置顶吧与屏蔽规则统一状态管理（ChangeNotifier）。
class FrostedStore extends ChangeNotifier {
  FrostedStore({
    required this.db,
    required this.prefs,
    required this.cookies,
  });

  final LocalDb db;
  final SharedPreferences prefs;
  final CookieVault cookies;

  List<AccountRecord> _accounts = [];
  String? _activeUid;
  List<BlockRule> _blocks = [];
  Set<String> _topForums = {};
  List<HistoryRecord> _visitedForums = [];
  int _topForumsVersion = 0;
  int _visitedForumsVersion = 0;
  /// 本机给吧友起的外号：uid → 备注。只存本地，不写回贴吧。
  Map<String, String> _remarks = {};
  int _remarksVersion = 0;
  final Map<String, RegExp?> _regexCache = {};
  final Map<String, Map<String, dynamic>> _noticeStateCache = {};

  List<AccountRecord> get accounts => List.unmodifiable(_accounts);
  String? get activeUid => _activeUid;
  List<BlockRule> get blocks => List.unmodifiable(_blocks);
  Set<String> get topForums => Set.unmodifiable(_topForums);

  /// 供 `context.select` 按标量订阅置顶吧变更，避免每次返回新 `Set.unmodifiable` 破坏相等性。
  int get topForumsVersion => _topForumsVersion;

  /// 最近进过的吧，首页「经过贴吧」横滑条用。进吧写入后自动刷新。
  List<HistoryRecord> get visitedForums => List.unmodifiable(_visitedForums);

  /// 供 `context.select` 按标量订阅「经过贴吧」变更。
  int get visitedForumsVersion => _visitedForumsVersion;

  /// 供 `context.select` 按标量订阅备注变更（换账号后也会变）。
  int get remarksVersion => _remarksVersion;

  /// 本地备注表（uid → 备注），界面上要按用户读单条时用 [remarkFor]。
  Map<String, String> get remarks => Map.unmodifiable(_remarks);

  AccountRecord? get currentAccount {
    if (_activeUid == null || _activeUid!.isEmpty) return null;
    for (final acc in _accounts) {
      if (acc.uid == _activeUid) return acc;
    }
    return null;
  }

  bool get isLoggedIn =>
      currentAccount != null && currentAccount!.bduss.isNotEmpty;

  /// 是否具备发言（回帖 / 收藏 / 点赞…）所需的完整凭据。
  ///
  /// 写接口要求 BDUSS + STOKEN + tbs 同时存在：只有 BDUSS 的会话能正常浏览，
  /// 但任何写操作都会被服务端回成 `用户未登录或登录失败`。
  bool get canWrite => currentAccount?.canWrite ?? false;

  /// 凭据缺哪一块，用于给用户一个能照着做的提示（空字符串表示不缺）。
  String get writeBlockReason => currentAccount?.writeBlockReason ?? '';

  String get bduss => currentAccount?.bduss ?? '';
  String get stoken => currentAccount?.stoken ?? '';
  String get tbs => currentAccount?.tbs ?? '';
  String get uid => currentAccount?.uid ?? '';
  String get zid => currentAccount?.zid ?? '';
  String get webCookie => currentAccount?.cookie ?? cookies.rawHeader;

  Future<void> init() async {
    _accounts = await db.getAccounts();
    _blocks = await db.getBlocks();
    _regexCache.clear();
    _topForums = await db.getTopForums();
    _visitedForums = await db.getHistory(type: 1, limit: 20);
    _topForumsVersion++;
    _visitedForumsVersion++;
    _remarks = _readRemarks();
    _remarksVersion++;
    final savedUid = prefs.getString('active_account_uid');
    if (savedUid != null && _accounts.any((a) => a.uid == savedUid)) {
      _activeUid = savedUid;
    } else if (_accounts.isNotEmpty) {
      _activeUid = _accounts.first.uid;
    }
    _syncVaultFromActive();
    notifyListeners();
  }

  // ---- 吧友备注 ----

  static const _remarksKey = 'user_remarks';

  Map<String, String> _readRemarks() {
    final raw = prefs.getString(_remarksKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, String>{};
      for (final entry in decoded.entries) {
        final uid = entry.key.toString();
        final remark = entry.value?.toString().trim() ?? '';
        if (uid.isEmpty || remark.isEmpty) continue;
        out[uid] = remark;
      }
      return out;
    } on FormatException {
      return {};
    }
  }

  /// 某个 uid 的备注；没设过返回空串。
  String remarkFor(int uid) {
    if (uid <= 0) return '';
    return _remarks['$uid'] ?? '';
  }

  /// 昵称显示：设过备注就用备注，否则退回原昵称。
  ///
  /// 楼层、动态卡片、主页标题都走这一个口子，备注才能处处生效。
  String nameFor(int uid, String fallback) {
    final remark = remarkFor(uid);
    return remark.isNotEmpty ? remark : fallback;
  }

  /// 写入 / 清除备注（传空串等于清除）。落盘失败不影响内存里的这份。
  Future<void> setRemark({required int uid, required String remark}) async {
    if (uid <= 0) return;
    final clean = remark.trim();
    final key = '$uid';
    if (clean.isEmpty) {
      if (_remarks.remove(key) == null) return;
    } else {
      if (_remarks[key] == clean) return;
      _remarks[key] = clean;
    }
    _remarksVersion++;
    notifyListeners();
    try {
      await prefs.setString(_remarksKey, jsonEncode(_remarks));
    } on Object {
      // 落盘失败只影响下次启动，当前这次交互照旧生效。
    }
  }

  void _syncVaultFromActive() {
    final acc = currentAccount;
    if (acc == null) {
      cookies.clear();
      return;
    }
    cookies.loadFromRaw(acc.cookie);
    if (acc.bduss.isNotEmpty) cookies.set('BDUSS', acc.bduss);
    if (acc.stoken.isNotEmpty) cookies.set('STOKEN', acc.stoken);
    if (acc.baiduId.isNotEmpty) cookies.set('BAIDUID', acc.baiduId);
  }

  Future<void> saveAccount(AccountRecord account, {bool activate = true}) async {
    final updated = account.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await db.upsertAccount(updated);
    _accounts = await db.getAccounts();
    if (activate) {
      _activeUid = updated.uid;
      await prefs.setString('active_account_uid', updated.uid);
      _syncVaultFromActive();
      await cookies.pushToWebView();
    }
    notifyListeners();
  }

  /// 翻页或进吧响应附带的新 `tbs` 静默落库：只更新内存与数据库，不推 WebView 也不触发全树重建。
  Future<void> updateActiveTbsSilently(String tbs) async {
    if (tbs.isEmpty || _activeUid == null || _activeUid!.isEmpty) return;
    final idx = _accounts.indexWhere((a) => a.uid == _activeUid);
    if (idx < 0) return;
    final current = _accounts[idx];
    if (current.bduss.isEmpty || current.tbs == tbs) return;
    final updated = current.copyWith(
      tbs: tbs,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _accounts[idx] = updated;
    await db.upsertAccount(updated);
  }

  Future<void> switchAccount(String uid) async {
    if (!_accounts.any((a) => a.uid == uid)) return;
    _activeUid = uid;
    await prefs.setString('active_account_uid', uid);
    _syncVaultFromActive();
    await cookies.pushToWebView();
    notifyListeners();
  }

  Future<void> removeAccount(String uid) async {
    await db.deleteAccount(uid);
    _accounts = await db.getAccounts();
    if (_activeUid == uid) {
      _activeUid = _accounts.isNotEmpty ? _accounts.first.uid : null;
      if (_activeUid != null) {
        await prefs.setString('active_account_uid', _activeUid!);
      } else {
        await prefs.remove('active_account_uid');
      }
      _syncVaultFromActive();
      if (_activeUid == null) {
        await cookies.clearWebView();
      } else {
        await cookies.pushToWebView();
      }
    }
    notifyListeners();
  }

  Future<void> logout() async {
    final cur = _activeUid;
    if (cur != null) {
      await removeAccount(cur);
    } else {
      cookies.clear();
      await cookies.clearWebView();
      notifyListeners();
    }
  }

  // ---- Top Forums ----

  bool isTopForum(String forumName) => _topForums.contains(forumName);

  Future<void> toggleTopForum(String forumName) async {
    final next = !_topForums.contains(forumName);
    await db.setTopForum(forumName, next);
    _topForums = await db.getTopForums();
    _topForumsVersion++;
    notifyListeners();
  }

  // ---- Blocks ----

  Future<void> addBlockRule({
    required BlockRuleType type,
    required String value,
    String label = '',
    bool isRegex = false,
    bool isWhitelist = false,
  }) async {
    final clean = value.trim();
    if (clean.isEmpty) return;
    final cleanLabel = label.trim();
    // 同一类型、同一匹配值且同属黑/白名单时不重复插入。
    final dup = _blocks.any(
      (b) =>
          b.type == type &&
          b.isWhitelist == isWhitelist &&
          b.isRegex == isRegex &&
          b.value.toLowerCase() == clean.toLowerCase(),
    );
    if (dup) return;
    await db.addBlock(
      BlockRule(
        type: type,
        value: clean,
        label: cleanLabel,
        isRegex: isRegex,
        isWhitelist: isWhitelist,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    _blocks = await db.getBlocks();
    _regexCache.clear();
    notifyListeners();
  }

  /// 按 UID 优先屏蔽用户（记录当时昵称作别名，防止对方改名后失效）；无 UID 时退回昵称。
  Future<void> blockUser({
    required int uid,
    required String displayName,
    bool isWhitelist = false,
  }) {
    final cleanName = displayName.trim();
    if (uid > 0) {
      return addBlockRule(
        type: BlockRuleType.user,
        value: '$uid',
        label: cleanName,
        isWhitelist: isWhitelist,
      );
    }
    return addBlockRule(
      type: BlockRuleType.user,
      value: cleanName,
      isWhitelist: isWhitelist,
    );
  }

  Future<void> updateBlockRule(BlockRule rule) async {
    final clean = rule.value.trim();
    if (rule.id <= 0 || clean.isEmpty) return;
    await db.updateBlock(rule.copyWith(value: clean, label: rule.label.trim()));
    _blocks = await db.getBlocks();
    _regexCache.clear();
    notifyListeners();
  }

  Future<void> removeBlockRule(int id) async {
    await db.deleteBlock(id);
    _blocks = await db.getBlocks();
    _regexCache.clear();
    notifyListeners();
  }

  RegExp? _compiledRegex(String pattern) {
    if (_regexCache.containsKey(pattern)) return _regexCache[pattern];
    try {
      return _regexCache[pattern] = RegExp(pattern, caseSensitive: false);
    } on FormatException {
      return _regexCache[pattern] = null;
    }
  }

  /// 检查内容/用户/贴吧是否命中屏蔽规则（白名单优先放行）。
  bool shouldBlock({
    String text = '',
    String userName = '',
    String userUid = '',
    String forumName = '',
  }) {
    if (_blocks.isEmpty) return false;
    final lowerText = text.toLowerCase();
    final lowerUser = userName.toLowerCase();
    final lowerForum = forumName.toLowerCase();

    bool matchesRule(BlockRule rule) {
      final val = rule.value.trim();
      if (val.isEmpty) return false;
      switch (rule.type) {
        case BlockRuleType.keyword:
          if (text.isEmpty) return false;
          if (rule.isRegex) {
            final re = _compiledRegex(val);
            return re != null && re.hasMatch(text);
          }
          return lowerText.contains(val.toLowerCase());
        case BlockRuleType.user:
          if (userUid.isNotEmpty && userUid == val) return true;
          return lowerUser.isNotEmpty && lowerUser == val.toLowerCase();
        case BlockRuleType.forum:
          return lowerForum.isNotEmpty && lowerForum == val.toLowerCase();
      }
    }

    for (final r in _blocks) {
      if (r.isWhitelist && matchesRule(r)) return false;
    }
    for (final r in _blocks) {
      if (!r.isWhitelist && matchesRule(r)) return true;
    }
    return false;
  }

  // ---- History & Drafts helpers ----

  Future<void> recordThreadHistory({
    required int threadId,
    required String title,
    required String forumName,
    String avatar = '',
  }) {
    return db.upsertHistory(
      HistoryRecord(
        type: 2,
        itemId: '$threadId',
        title: title.isNotEmpty ? title : '帖子 #$threadId',
        subtitle: forumName.isNotEmpty ? '$forumName吧' : '',
        avatar: avatar,
        extra: forumName,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> recordForumHistory({
    required String forumName,
    String avatar = '',
  }) async {
    await db.upsertHistory(
      HistoryRecord(
        type: 1,
        itemId: forumName,
        title: '$forumName吧',
        subtitle: '贴吧',
        avatar: avatar,
        extra: forumName,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await reloadVisitedForums();
  }

  /// 从「经过贴吧」里移除单个吧（只删浏览历史记录，不影响关注）。
  Future<void> removeVisitedForum(String forumName) async {
    if (forumName.isEmpty) return;
    await db.deleteHistory(1, forumName);
    await reloadVisitedForums();
  }

  /// 清空全部贴吧浏览记录后刷新首页横条。
  Future<void> clearVisitedForums() async {
    await db.clearHistory(type: 1);
    await reloadVisitedForums();
  }

  /// 从数据库重读「经过贴吧」并通知首页横条刷新。
  Future<void> reloadVisitedForums() async {
    _visitedForums = await db.getHistory(type: 1, limit: 20);
    _visitedForumsVersion++;
    notifyListeners();
  }

  // ---- 消息通知：每个账号一份（已读 id + 最近一屏） ----

  /// 这个账号上次落盘的通知状态：`items` / `seen` / `at`（上次拉取时间）。
  Map<String, dynamic> noticeState(String uid) {
    if (uid.isEmpty) return <String, dynamic>{};
    final cached = _noticeStateCache[uid];
    if (cached != null) return cached;
    final raw = prefs.getString('notice_state_$uid');
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, dynamic>{};
      final map = {for (final e in decoded.entries) e.key.toString(): e.value};
      _noticeStateCache[uid] = map;
      return map;
    } on FormatException {
      return <String, dynamic>{};
    }
  }

  void saveNoticeState(
    String uid, {
    required List<Map<String, dynamic>> items,
    required List<String> seen,
    int? checkedAt,
  }) {
    if (uid.isEmpty) return;
    final map = <String, dynamic>{
      'items': items,
      'seen': seen,
      'at': ?checkedAt,
    };
    _noticeStateCache[uid] = map;
    prefs.setString('notice_state_$uid', jsonEncode(map));
  }

  /// 后台通知检查落盘后重读磁盘，清掉内存旧缓存。
  Future<void> reloadNoticeStateFromPrefs() async {
    await prefs.reload();
    _noticeStateCache.clear();
  }
}
