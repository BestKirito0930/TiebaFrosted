import 'dart:io' show Platform;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'im_models.dart';
import 'im_proto.dart';

export 'im_models.dart';

/// 本地数据库条目模型（对应 TiebaLite Room 6 张表：accounts / blocks / drafts / history / search_history / top_forums）。
class AccountRecord {
  const AccountRecord({
    required this.uid,
    required this.name,
    this.nameShow = '',
    this.portrait = '',
    required this.bduss,
    this.stoken = '',
    this.tbs = '',
    this.cookie = '',
    this.zid = '',
    this.baiduId = '',
    this.updatedAt = 0,
  });

  final String uid;
  final String name;
  final String nameShow;
  final String portrait;
  final String bduss;
  final String stoken;
  final String tbs;
  final String cookie;
  final String zid;
  final String baiduId;
  final int updatedAt;

  String get displayName => nameShow.isNotEmpty ? nameShow : name;

  /// 写操作（回帖、收藏、点赞…）需要的凭据是否齐全。
  ///
  /// 贴吧的写接口同时校验 BDUSS、STOKEN 与 tbs，缺任一项都会回
  /// `用户未登录或登录失败`；浏览接口只认 BDUSS，所以「能看不能发」正是
  /// 半套凭据的典型表现。
  bool get canWrite => bduss.isNotEmpty && stoken.isNotEmpty && tbs.isNotEmpty;

  /// 缺哪一块凭据（空字符串表示不缺），用于提示用户怎么补。
  String get writeBlockReason {
    final missing = <String>[
      if (stoken.isEmpty) 'STOKEN',
      if (tbs.isEmpty) 'tbs',
      if (bduss.isEmpty) 'BDUSS',
    ];
    return missing.isEmpty ? '' : missing.join(' / ');
  }

  AccountRecord copyWith({
    String? name,
    String? nameShow,
    String? portrait,
    String? bduss,
    String? stoken,
    String? tbs,
    String? cookie,
    String? zid,
    String? baiduId,
    int? updatedAt,
  }) => AccountRecord(
    uid: uid,
    name: name ?? this.name,
    nameShow: nameShow ?? this.nameShow,
    portrait: portrait ?? this.portrait,
    bduss: bduss ?? this.bduss,
    stoken: stoken ?? this.stoken,
    tbs: tbs ?? this.tbs,
    cookie: cookie ?? this.cookie,
    zid: zid ?? this.zid,
    baiduId: baiduId ?? this.baiduId,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object?> toMap() => {
    'uid': uid,
    'name': name,
    'name_show': nameShow,
    'portrait': portrait,
    'bduss': bduss,
    'stoken': stoken,
    'tbs': tbs,
    'cookie': cookie,
    'zid': zid,
    'baidu_id': baiduId,
    'updated_at': updatedAt,
  };

  factory AccountRecord.fromMap(Map<String, Object?> m) => AccountRecord(
    uid: (m['uid'] ?? '').toString(),
    name: (m['name'] ?? '').toString(),
    nameShow: (m['name_show'] ?? '').toString(),
    portrait: (m['portrait'] ?? '').toString(),
    bduss: (m['bduss'] ?? '').toString(),
    stoken: (m['stoken'] ?? '').toString(),
    tbs: (m['tbs'] ?? '').toString(),
    cookie: (m['cookie'] ?? '').toString(),
    zid: (m['zid'] ?? '').toString(),
    baiduId: (m['baidu_id'] ?? '').toString(),
    updatedAt: (m['updated_at'] as num?)?.toInt() ?? 0,
  );
}

enum BlockRuleType { keyword, user, forum }

class BlockRule {
  const BlockRule({
    this.id = 0,
    required this.type,
    required this.value,
    this.label = '',
    this.isRegex = false,
    this.isWhitelist = false,
    this.createdAt = 0,
  });

  final int id;
  final BlockRuleType type;
  final String value;

  /// 规则展示别名（例如按 UID 屏蔽用户时记录当时昵称，便于在屏蔽列表里认出是谁）。
  final String label;
  final bool isRegex;
  final bool isWhitelist;
  final int createdAt;

  /// 列表中给用户看的主标题：带别名时优先显示别名，否则显示原匹配值。
  String get displayTitle => label.isNotEmpty ? label : value;

  BlockRule copyWith({
    int? id,
    BlockRuleType? type,
    String? value,
    String? label,
    bool? isRegex,
    bool? isWhitelist,
    int? createdAt,
  }) => BlockRule(
    id: id ?? this.id,
    type: type ?? this.type,
    value: value ?? this.value,
    label: label ?? this.label,
    isRegex: isRegex ?? this.isRegex,
    isWhitelist: isWhitelist ?? this.isWhitelist,
    createdAt: createdAt ?? this.createdAt,
  );

  Map<String, Object?> toMap() => {
    if (id > 0) 'id': id,
    'type': type.index,
    'value': value,
    'label': label,
    'is_regex': isRegex ? 1 : 0,
    'is_whitelist': isWhitelist ? 1 : 0,
    'created_at': createdAt,
  };

  factory BlockRule.fromMap(Map<String, Object?> m) {
    final idx = (m['type'] as num?)?.toInt() ?? 0;
    return BlockRule(
      id: (m['id'] as num?)?.toInt() ?? 0,
      type: BlockRuleType.values[idx.clamp(0, BlockRuleType.values.length - 1)],
      value: (m['value'] ?? '').toString(),
      label: (m['label'] ?? '').toString(),
      isRegex: ((m['is_regex'] as num?)?.toInt() ?? 0) != 0,
      isWhitelist: ((m['is_whitelist'] as num?)?.toInt() ?? 0) != 0,
      createdAt: (m['created_at'] as num?)?.toInt() ?? 0,
    );
  }
}

class HistoryRecord {
  const HistoryRecord({
    required this.type, // 1=forum, 2=thread
    required this.itemId,
    required this.title,
    this.subtitle = '',
    this.avatar = '',
    this.extra = '',
    required this.timestamp,
  });

  final int type;
  final String itemId;
  final String title;
  final String subtitle;
  final String avatar;
  final String extra;
  final int timestamp;

  Map<String, Object?> toMap() => {
    'type': type,
    'item_id': itemId,
    'title': title,
    'subtitle': subtitle,
    'avatar': avatar,
    'extra': extra,
    'timestamp': timestamp,
  };

  factory HistoryRecord.fromMap(Map<String, Object?> m) => HistoryRecord(
    type: (m['type'] as num?)?.toInt() ?? 2,
    itemId: (m['item_id'] ?? '').toString(),
    title: (m['title'] ?? '').toString(),
    subtitle: (m['subtitle'] ?? '').toString(),
    avatar: (m['avatar'] ?? '').toString(),
    extra: (m['extra'] ?? '').toString(),
    timestamp: (m['timestamp'] as num?)?.toInt() ?? 0,
  );

  /// 标题、副标题、吧名任一命中即算匹配；[lowerKeyword] 需已转小写。
  bool matchesKeyword(String lowerKeyword) =>
      title.toLowerCase().contains(lowerKeyword) ||
      subtitle.toLowerCase().contains(lowerKeyword) ||
      extra.toLowerCase().contains(lowerKeyword);
}

class DraftRecord {
  const DraftRecord({
    required this.key,
    required this.content,
    this.title = '',
    this.extra = '',
    required this.updatedAt,
  });

  final String key;
  final String content;
  final String title;

  /// 结构化上下文（JSON）：记录来源贴吧、帖子标题、引用楼层或私信对象，供草稿箱展示与续写。
  final String extra;
  final int updatedAt;

  Map<String, Object?> toMap() => {
    'draft_key': key,
    'content': content,
    'title': title,
    'extra': extra,
    'updated_at': updatedAt,
  };

  factory DraftRecord.fromMap(Map<String, Object?> m) => DraftRecord(
    key: (m['draft_key'] ?? '').toString(),
    content: (m['content'] ?? '').toString(),
    title: (m['title'] ?? '').toString(),
    extra: (m['extra'] ?? '').toString(),
    updatedAt: (m['updated_at'] as num?)?.toInt() ?? 0,
  );
}

/// 单帖阅读进度（用于长帖重新进入时一键续看到上次楼层）。
class ThreadProgressRecord {
  const ThreadProgressRecord({
    required this.threadId,
    required this.floor,
    this.postId = 0,
    this.page = 1,
    required this.updatedAt,
  });

  final int threadId;
  final int floor;
  final int postId;
  final int page;
  final int updatedAt;

  Map<String, Object?> toMap() => {
    'thread_id': threadId,
    'floor': floor,
    'post_id': postId,
    'page': page,
    'updated_at': updatedAt,
  };

  factory ThreadProgressRecord.fromMap(Map<String, Object?> m) =>
      ThreadProgressRecord(
        threadId: (m['thread_id'] as num?)?.toInt() ?? 0,
        floor: (m['floor'] as num?)?.toInt() ?? 0,
        postId: (m['post_id'] as num?)?.toInt() ?? 0,
        page: (m['page'] as num?)?.toInt() ?? 1,
        updatedAt: (m['updated_at'] as num?)?.toInt() ?? 0,
      );
}

/// 本地 SQLite 数据库（附带纯内存模式用于 Dart 单测）。
class LocalDb {
  LocalDb._(this._db);

  final Database? _db;
  bool get _isMemory => _db == null;

  final Map<String, AccountRecord> _memAccounts = {};
  final List<BlockRule> _memBlocks = [];
  int _memBlockSeq = 1;
  final Map<String, DraftRecord> _memDrafts = {};
  final List<HistoryRecord> _memHistory = [];
  final List<String> _memSearch = [];
  final Set<String> _memTopForums = {};
  final Map<String, ImSyncStateRecord> _memImSync = {};
  final Map<String, ImConversationRecord> _memImConversations = {};
  final List<ImMessageRecord> _memImMessages = [];
  final Map<int, ThreadProgressRecord> _memThreadProgress = {};
  int _memImMsgSeq = 1;

  static Future<void> _createImTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS im_sync_state (
        account_uid TEXT PRIMARY KEY,
        priv_gid INTEGER NOT NULL DEFAULT 0,
        last_synced_msg_id INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS im_conversations (
        account_uid TEXT NOT NULL,
        peer_uid INTEGER NOT NULL,
        peer_name TEXT NOT NULL DEFAULT '',
        peer_name_show TEXT NOT NULL DEFAULT '',
        peer_portrait TEXT NOT NULL DEFAULT '',
        last_msg_id INTEGER NOT NULL DEFAULT 0,
        last_local_msg_id INTEGER NOT NULL DEFAULT 0,
        last_content TEXT NOT NULL DEFAULT '',
        last_msg_type INTEGER NOT NULL DEFAULT 1,
        last_time INTEGER NOT NULL DEFAULT 0,
        unread_count INTEGER NOT NULL DEFAULT 0,
        peer_read_msg_id INTEGER NOT NULL DEFAULT 0,
        my_reported_read_msg_id INTEGER NOT NULL DEFAULT 0,
        pinned INTEGER NOT NULL DEFAULT 0,
        hidden INTEGER NOT NULL DEFAULT 0,
        muted INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (account_uid, peer_uid)
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_im_conv_sort
      ON im_conversations (account_uid, hidden, pinned DESC, last_time DESC)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS im_messages (
        local_id INTEGER PRIMARY KEY AUTOINCREMENT,
        account_uid TEXT NOT NULL,
        peer_uid INTEGER NOT NULL,
        server_msg_id INTEGER NOT NULL DEFAULT 0,
        record_id INTEGER NOT NULL DEFAULT 0,
        direction INTEGER NOT NULL DEFAULT 0,
        msg_type INTEGER NOT NULL DEFAULT 1,
        content TEXT NOT NULL DEFAULT '',
        create_time INTEGER NOT NULL DEFAULT 0,
        status INTEGER NOT NULL DEFAULT 1,
        fail_reason TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_im_msg_dedup
      ON im_messages (account_uid, server_msg_id)
      WHERE server_msg_id > 0
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_im_msg_peer
      ON im_messages (account_uid, peer_uid, create_time DESC, local_id DESC)
    ''');
  }

  /// 桌面平台没有 sqflite 的原生插件实现，必须换成 `sqflite_common_ffi`。
  static bool get isDesktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  static bool _ffiFactoryReady = false;

  /// 桌面数据库的落盘位置。
  ///
  /// 不能直接用 `getDatabasesPath()`：FFI 工厂那个实现返回的是**当前工作目录**
  /// 下的 `.dart_tool/sqflite_common_ffi/databases`（只适合跑测试），装好之后
  /// 用户换个工作目录启动就会得到另一个空库。桌面改用 path_provider 的应用
  /// 数据目录（Windows 上是 `%APPDATA%\<Company>\<Product>`）。
  static Future<String> databasePath() async {
    if (isDesktop) {
      if (!_ffiFactoryReady) {
        ffi.sqfliteFfiInit();
        databaseFactory = ffi.databaseFactoryFfi;
        _ffiFactoryReady = true;
      }
      final dir = await getApplicationSupportDirectory();
      await dir.create(recursive: true);
      return p.join(dir.path, 'tieba_frosted.db');
    }
    final dir = await getDatabasesPath();
    return p.join(dir, 'tieba_frosted.db');
  }

  static Future<void> _createThreadProgressTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS thread_progress (
        thread_id INTEGER PRIMARY KEY,
        floor INTEGER NOT NULL DEFAULT 0,
        post_id INTEGER NOT NULL DEFAULT 0,
        page INTEGER NOT NULL DEFAULT 1,
        updated_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<void> _tryAlter(Database db, String sql) async {
    try {
      await db.execute(sql);
    } on Object {
      // 列已存在时忽略（例如从 v1 升 v3 时新表已含该列）。
    }
  }

  static Future<LocalDb> open() async {
    final path = await databasePath();
    final db = await openDatabase(
      path,
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE accounts (
            uid TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            name_show TEXT NOT NULL DEFAULT '',
            portrait TEXT NOT NULL DEFAULT '',
            bduss TEXT NOT NULL,
            stoken TEXT NOT NULL DEFAULT '',
            tbs TEXT NOT NULL DEFAULT '',
            cookie TEXT NOT NULL DEFAULT '',
            zid TEXT NOT NULL DEFAULT '',
            baidu_id TEXT NOT NULL DEFAULT '',
            updated_at INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE blocks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            type INTEGER NOT NULL,
            value TEXT NOT NULL,
            label TEXT NOT NULL DEFAULT '',
            is_regex INTEGER NOT NULL DEFAULT 0,
            is_whitelist INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE drafts (
            draft_key TEXT PRIMARY KEY,
            content TEXT NOT NULL,
            title TEXT NOT NULL DEFAULT '',
            extra TEXT NOT NULL DEFAULT '',
            updated_at INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE history (
            type INTEGER NOT NULL,
            item_id TEXT NOT NULL,
            title TEXT NOT NULL,
            subtitle TEXT NOT NULL DEFAULT '',
            avatar TEXT NOT NULL DEFAULT '',
            extra TEXT NOT NULL DEFAULT '',
            timestamp INTEGER NOT NULL,
            PRIMARY KEY (type, item_id)
          )
        ''');
        await db.execute('''
          CREATE TABLE search_history (
            keyword TEXT PRIMARY KEY,
            timestamp INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE top_forums (
            forum_name TEXT PRIMARY KEY,
            created_at INTEGER NOT NULL
          )
        ''');
        await _createImTables(db);
        await _createThreadProgressTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createImTables(db);
        }
        if (oldVersion < 3) {
          await _tryAlter(
            db,
            "ALTER TABLE blocks ADD COLUMN label TEXT NOT NULL DEFAULT ''",
          );
          await _tryAlter(
            db,
            "ALTER TABLE drafts ADD COLUMN extra TEXT NOT NULL DEFAULT ''",
          );
          await _tryAlter(
            db,
            'ALTER TABLE im_conversations ADD COLUMN muted INTEGER NOT NULL DEFAULT 0',
          );
          await _createThreadProgressTable(db);
        }
      },
    );
    return LocalDb._(db);
  }

  factory LocalDb.inMemory() => LocalDb._(null);

  // ---- Accounts ----

  Future<List<AccountRecord>> getAccounts() async {
    if (_isMemory) {
      return _memAccounts.values.toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    final rows = await _db!.query('accounts', orderBy: 'updated_at DESC');
    return rows.map(AccountRecord.fromMap).toList();
  }

  Future<void> upsertAccount(AccountRecord record) async {
    if (_isMemory) {
      _memAccounts[record.uid] = record;
      return;
    }
    await _db!.insert(
      'accounts',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteAccount(String uid) async {
    if (_isMemory) {
      _memAccounts.remove(uid);
      return;
    }
    await _db!.delete('accounts', where: 'uid = ?', whereArgs: [uid]);
  }

  // ---- Blocks ----

  Future<List<BlockRule>> getBlocks() async {
    if (_isMemory) return List.unmodifiable(_memBlocks);
    final rows = await _db!.query('blocks', orderBy: 'created_at DESC');
    return rows.map(BlockRule.fromMap).toList();
  }

  Future<int> addBlock(BlockRule rule) async {
    if (_isMemory) {
      final id = _memBlockSeq++;
      _memBlocks.insert(
        0,
        rule.copyWith(id: id),
      );
      return id;
    }
    return _db!.insert('blocks', rule.toMap());
  }

  Future<void> updateBlock(BlockRule rule) async {
    if (rule.id <= 0) return;
    if (_isMemory) {
      final idx = _memBlocks.indexWhere((b) => b.id == rule.id);
      if (idx >= 0) _memBlocks[idx] = rule;
      return;
    }
    await _db!.update(
      'blocks',
      rule.toMap(),
      where: 'id = ?',
      whereArgs: [rule.id],
    );
  }

  Future<void> deleteBlock(int id) async {
    if (_isMemory) {
      _memBlocks.removeWhere((b) => b.id == id);
      return;
    }
    await _db!.delete('blocks', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Drafts ----

  Future<List<DraftRecord>> getAllDrafts({int limit = 200}) async {
    if (_isMemory) {
      final list = _memDrafts.values.toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list.take(limit).toList();
    }
    final rows = await _db!.query(
      'drafts',
      orderBy: 'updated_at DESC',
      limit: limit,
    );
    return rows.map(DraftRecord.fromMap).toList();
  }

  Future<DraftRecord?> getDraft(String key) async {
    if (_isMemory) return _memDrafts[key];
    final rows = await _db!.query(
      'drafts',
      where: 'draft_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DraftRecord.fromMap(rows.first);
  }

  Future<void> saveDraft(DraftRecord draft) async {
    if (_isMemory) {
      _memDrafts[draft.key] = draft;
      return;
    }
    await _db!.insert(
      'drafts',
      draft.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteDraft(String key) async {
    if (_isMemory) {
      _memDrafts.remove(key);
      return;
    }
    await _db!.delete('drafts', where: 'draft_key = ?', whereArgs: [key]);
  }

  Future<void> clearDrafts() async {
    if (_isMemory) {
      _memDrafts.clear();
      return;
    }
    await _db!.delete('drafts');
  }

  // ---- Thread Reading Progress ----

  Future<ThreadProgressRecord?> getThreadProgress(int threadId) async {
    if (threadId <= 0) return null;
    if (_isMemory) return _memThreadProgress[threadId];
    final rows = await _db!.query(
      'thread_progress',
      where: 'thread_id = ?',
      whereArgs: [threadId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ThreadProgressRecord.fromMap(rows.first);
  }

  Future<void> saveThreadProgress(ThreadProgressRecord record) async {
    if (record.threadId <= 0) return;
    if (_isMemory) {
      _memThreadProgress[record.threadId] = record;
      return;
    }
    await _db!.insert(
      'thread_progress',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteThreadProgress(int threadId) async {
    if (threadId <= 0) return;
    if (_isMemory) {
      _memThreadProgress.remove(threadId);
      return;
    }
    await _db!.delete(
      'thread_progress',
      where: 'thread_id = ?',
      whereArgs: [threadId],
    );
  }

  // ---- History ----

  /// 读取浏览历史，[keyword] 非空时按标题 / 副标题 / 吧名模糊匹配。
  Future<List<HistoryRecord>> getHistory({
    int? type,
    String? keyword,
    int limit = 200,
  }) async {
    final query = (keyword ?? '').trim().toLowerCase();
    if (_isMemory) {
      Iterable<HistoryRecord> list = type == null
          ? _memHistory
          : _memHistory.where((h) => h.type == type);
      if (query.isNotEmpty) {
        list = list.where((h) => h.matchesKeyword(query));
      }
      return list.take(limit).toList();
    }
    final clauses = <String>[];
    final args = <Object?>[];
    if (type != null) {
      clauses.add('type = ?');
      args.add(type);
    }
    if (query.isNotEmpty) {
      final like = '%${_escapeLike(query)}%';
      clauses.add(
        "(title LIKE ? ESCAPE '\\' OR subtitle LIKE ? ESCAPE '\\' "
        "OR extra LIKE ? ESCAPE '\\')",
      );
      args.addAll([like, like, like]);
    }
    final rows = await _db!.query(
      'history',
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'timestamp DESC',
      limit: limit,
    );
    return rows.map(HistoryRecord.fromMap).toList();
  }

  Future<void> upsertHistory(HistoryRecord record) async {
    if (_isMemory) {
      _memHistory.removeWhere(
        (h) => h.type == record.type && h.itemId == record.itemId,
      );
      _memHistory.insert(0, record);
      if (_memHistory.length > 300) _memHistory.removeLast();
      return;
    }
    await _db!.insert(
      'history',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteHistory(int type, String itemId) async {
    if (_isMemory) {
      _memHistory.removeWhere((h) => h.type == type && h.itemId == itemId);
      return;
    }
    await _db!.delete(
      'history',
      where: 'type = ? AND item_id = ?',
      whereArgs: [type, itemId],
    );
  }

  Future<void> clearHistory({int? type}) async {
    if (_isMemory) {
      if (type == null) {
        _memHistory.clear();
      } else {
        _memHistory.removeWhere((h) => h.type == type);
      }
      return;
    }
    if (type == null) {
      await _db!.delete('history');
    } else {
      await _db!.delete('history', where: 'type = ?', whereArgs: [type]);
    }
  }

  // ---- Search History ----

  Future<List<String>> getSearchHistory({int limit = 30}) async {
    if (_isMemory) return _memSearch.take(limit).toList();
    final rows = await _db!.query(
      'search_history',
      orderBy: 'timestamp DESC',
      limit: limit,
    );
    return rows.map((r) => (r['keyword'] ?? '').toString()).toList();
  }

  Future<void> addSearchHistory(String keyword) async {
    final clean = keyword.trim();
    if (clean.isEmpty) return;
    if (_isMemory) {
      _memSearch.remove(clean);
      _memSearch.insert(0, clean);
      if (_memSearch.length > 30) _memSearch.removeLast();
      return;
    }
    await _db!.insert(
      'search_history',
      {
        'keyword': clean,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteSearchHistory(String keyword) async {
    if (_isMemory) {
      _memSearch.remove(keyword);
      return;
    }
    await _db!.delete(
      'search_history',
      where: 'keyword = ?',
      whereArgs: [keyword],
    );
  }

  Future<void> clearSearchHistory() async {
    if (_isMemory) {
      _memSearch.clear();
      return;
    }
    await _db!.delete('search_history');
  }

  // ---- Top Forums ----

  Future<Set<String>> getTopForums() async {
    if (_isMemory) return Set.unmodifiable(_memTopForums);
    final rows = await _db!.query('top_forums', orderBy: 'created_at ASC');
    return rows.map((r) => (r['forum_name'] ?? '').toString()).toSet();
  }

  Future<void> setTopForum(String forumName, bool isTop) async {
    if (_isMemory) {
      if (isTop) {
        _memTopForums.add(forumName);
      } else {
        _memTopForums.remove(forumName);
      }
      return;
    }
    if (isTop) {
      await _db!.insert(
        'top_forums',
        {
          'forum_name': forumName,
          'created_at': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } else {
      await _db!.delete(
        'top_forums',
        where: 'forum_name = ?',
        whereArgs: [forumName],
      );
    }
  }

  // ---- Private Messages (IM) ----

  String _convKey(String accountUid, int peerUid) => '$accountUid:$peerUid';

  Future<ImSyncStateRecord> getImSyncState(String accountUid) async {
    if (_isMemory) {
      return _memImSync[accountUid] ??
          ImSyncStateRecord(accountUid: accountUid);
    }
    final rows = await _db!.query(
      'im_sync_state',
      where: 'account_uid = ?',
      whereArgs: [accountUid],
      limit: 1,
    );
    if (rows.isEmpty) return ImSyncStateRecord(accountUid: accountUid);
    return ImSyncStateRecord.fromMap(rows.first);
  }

  Future<void> saveImSyncState(ImSyncStateRecord record) async {
    if (_isMemory) {
      _memImSync[record.accountUid] = record;
      return;
    }
    await _db!.insert(
      'im_sync_state',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<ImConversationRecord>> getImConversations(
    String accountUid, {
    bool includeHidden = false,
  }) async {
    if (_isMemory) {
      final list = _memImConversations.values
          .where(
            (c) => c.accountUid == accountUid && (includeHidden || !c.hidden),
          )
          .toList();
      list.sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        final t = b.lastTime.compareTo(a.lastTime);
        if (t != 0) return t;
        return b.peerUid.compareTo(a.peerUid);
      });
      return list;
    }
    final rows = await _db!.query(
      'im_conversations',
      where: includeHidden
          ? 'account_uid = ?'
          : 'account_uid = ? AND hidden = 0',
      whereArgs: [accountUid],
      orderBy: 'pinned DESC, last_time DESC, peer_uid DESC',
    );
    return rows.map(ImConversationRecord.fromMap).toList();
  }

  Future<ImConversationRecord?> getImConversation(
    String accountUid,
    int peerUid,
  ) async {
    if (_isMemory) {
      return _memImConversations[_convKey(accountUid, peerUid)];
    }
    final rows = await _db!.query(
      'im_conversations',
      where: 'account_uid = ? AND peer_uid = ?',
      whereArgs: [accountUid, peerUid],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ImConversationRecord.fromMap(rows.first);
  }

  Future<void> upsertImConversation(ImConversationRecord record) async {
    if (_isMemory) {
      _memImConversations[_convKey(record.accountUid, record.peerUid)] = record;
      return;
    }
    await _db!.insert(
      'im_conversations',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteImConversation(
    String accountUid,
    int peerUid, {
    bool clearMessages = true,
  }) async {
    if (_isMemory) {
      _memImConversations.remove(_convKey(accountUid, peerUid));
      if (clearMessages) {
        _memImMessages.removeWhere(
          (m) => m.accountUid == accountUid && m.peerUid == peerUid,
        );
      }
      return;
    }
    await _db!.delete(
      'im_conversations',
      where: 'account_uid = ? AND peer_uid = ?',
      whereArgs: [accountUid, peerUid],
    );
    if (clearMessages) {
      await clearImConversationMessages(accountUid, peerUid);
    }
  }

  /// 按时间倒序（最新在 index 0）分页查询会话消息。
  Future<List<ImMessageRecord>> getImMessages(
    String accountUid,
    int peerUid, {
    int limit = 30,
    int? beforeLocalId,
  }) async {
    if (_isMemory) {
      final list = _memImMessages
          .where(
            (m) =>
                m.accountUid == accountUid &&
                m.peerUid == peerUid &&
                (beforeLocalId == null || m.localId < beforeLocalId),
          )
          .toList();
      list.sort((a, b) {
        final t = b.createTime.compareTo(a.createTime);
        if (t != 0) return t;
        return b.localId.compareTo(a.localId);
      });
      return list.take(limit).toList();
    }
    final where = beforeLocalId == null
        ? 'account_uid = ? AND peer_uid = ?'
        : 'account_uid = ? AND peer_uid = ? AND local_id < ?';
    final args = beforeLocalId == null
        ? [accountUid, peerUid]
        : [accountUid, peerUid, beforeLocalId];
    final rows = await _db!.query(
      'im_messages',
      where: where,
      whereArgs: args,
      orderBy: 'create_time DESC, local_id DESC',
      limit: limit,
    );
    return rows.map(ImMessageRecord.fromMap).toList();
  }

  /// 插入一条私信消息；若 `serverMsgId > 0` 且同账号已存在则幂等忽略并返回 `null`。
  Future<ImMessageRecord?> insertImMessage(ImMessageRecord record) async {
    if (_isMemory) {
      if (record.serverMsgId > 0) {
        final exists = _memImMessages.any(
          (m) =>
              m.accountUid == record.accountUid &&
              m.serverMsgId == record.serverMsgId,
        );
        if (exists) return null;
      }
      final saved = record.copyWith(localId: _memImMsgSeq++);
      _memImMessages.add(saved);
      return saved;
    }
    final rowId = await _db!.insert(
      'im_messages',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    if (rowId <= 0) return null;
    return record.copyWith(localId: rowId);
  }

  Future<void> updateImMessage(ImMessageRecord record) async {
    if (record.localId <= 0) return;
    if (_isMemory) {
      final idx = _memImMessages.indexWhere((m) => m.localId == record.localId);
      if (idx >= 0) _memImMessages[idx] = record;
      return;
    }
    await _db!.update(
      'im_messages',
      record.toMap(),
      where: 'local_id = ?',
      whereArgs: [record.localId],
    );
  }

  Future<void> deleteImMessage(int localId) async {
    if (_isMemory) {
      _memImMessages.removeWhere((m) => m.localId == localId);
      return;
    }
    await _db!.delete(
      'im_messages',
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  /// 在指定私信会话的本地记录里按关键词检索文本消息（最新在前）。
  Future<List<ImMessageRecord>> searchImMessages(
    String accountUid,
    int peerUid,
    String keyword, {
    int limit = 50,
  }) async {
    final q = keyword.trim().toLowerCase();
    if (q.isEmpty) return const [];
    if (_isMemory) {
      final list = _memImMessages
          .where(
            (m) =>
                m.accountUid == accountUid &&
                m.peerUid == peerUid &&
                m.isPlainText &&
                m.content.toLowerCase().contains(q),
          )
          .toList();
      list.sort((a, b) {
        final t = b.createTime.compareTo(a.createTime);
        if (t != 0) return t;
        return b.localId.compareTo(a.localId);
      });
      return list.take(limit).toList();
    }
    final like = '%${_escapeLike(q)}%';
    final rows = await _db!.query(
      'im_messages',
      where:
          "account_uid = ? AND peer_uid = ? AND msg_type = ? "
          "AND LOWER(content) LIKE ? ESCAPE '\\'",
      whereArgs: [accountUid, peerUid, TiebaImMsgType.text, like],
      orderBy: 'create_time DESC, local_id DESC',
      limit: limit,
    );
    return rows.map(ImMessageRecord.fromMap).toList();
  }

  Future<void> clearImConversationMessages(
    String accountUid,
    int peerUid,
  ) async {
    if (_isMemory) {
      _memImMessages.removeWhere(
        (m) => m.accountUid == accountUid && m.peerUid == peerUid,
      );
      return;
    }
    await _db!.delete(
      'im_messages',
      where: 'account_uid = ? AND peer_uid = ?',
      whereArgs: [accountUid, peerUid],
    );
  }
}

/// 让用户输入里的 `%`、`_`、`\` 按字面匹配，而不是当 SQL 通配符。
String _escapeLike(String value) => value
    .replaceAll(r'\', r'\\')
    .replaceAll('%', r'\%')
    .replaceAll('_', r'\_');
