import 'dart:async';

import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/im_center.dart';
import '../../data/models.dart';
import '../../data/notice_center.dart';
import '../../data/repo.dart';
import '../../data/settings.dart';
import '../../data/store.dart';
import '../../data/tab_cache.dart';
import '../chrome.dart';
import '../routes.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';
import '../widgets/notice_card.dart';
import '../widgets/refresh.dart';
import '../widgets/segmented_capsule.dart';
import '../widgets/swipe_pager.dart';
import 'private_message_list.dart';

/// 消息中心：回复我 / 赞我 / @提到 / 私信。
///
/// 四个分栏各自保活，回复 / 点赞 / @提到 接入本地快照缓存，私信直连本地 IM
/// 中枢；首次切换不重载，支持下拉与底栏双击回顶刷新。
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotifyTabState {
  final ScrollController scroll = ScrollController();
  List<NotificationItem> items = [];
  bool loading = false;
  bool loadingMore = false;
  bool loadMoreQueued = false;
  bool hasMore = false;
  bool loadedOnce = false;

  /// 补全进行中：卡片先画骨架条，避免「先空一块、再突然填上」的跳动。
  bool hydrating = false;

  /// 这一屏已经补到没有缺口（或补过一轮），用来决定还要不要画骨架。
  bool filled = false;

  /// 至少跑过一轮补全，避免首帧就 flash 骨架。
  bool hydrateOnce = false;

  int page = 1;
  String? error;

  void dispose() => scroll.dispose();
}

class _NotificationsPageState extends State<NotificationsPage> {
  /// 三个通知分栏（回复我 / 赞我 / @提到）；第四个「私信」走本地 IM。
  static const int _tabCount = 3;
  static const int _dmTab = 3;

  /// 一次补多少条资料，避免一进页面就打一串请求。
  static const int _hydrateBatch = 8;

  static const List<(int, String)> _segments = [
    (0, '回复我'),
    (1, '赞我'),
    (2, '@提到'),
  ];

  /// 分栏 → 通知类型，卡片文案与通知中心共用一套。
  static NoticeKind kindOf(int tab) => switch (tab) {
    0 => NoticeKind.reply,
    1 => NoticeKind.like,
    _ => NoticeKind.at,
  };

  final List<_NotifyTabState> _states = [
    for (var i = 0; i < _tabCount; i++) _NotifyTabState(),
  ];
  final ScrollController _dmScroll = ScrollController();
  ChromeController? _chrome;
  int _lastNotifyRefresh = 0;
  int _tab = 0; // 0=回复我的, 1=赞我的, 2=@我的, 3=私信

  /// 磁盘上的补全缓存，按账号各读一次；写回后置空下次重读。
  Map<int, ({String name, String portrait})>? _userBriefDisk;
  Map<int, ({String title, String forum, String abstract})>? _threadBriefDisk;

  /// 缓存对应的账号：换号后必须重读，否则会把上一个号的名字套到新号上。
  String _briefAccountKey = '';

  String get _accountKey => context.read<FrostedStore>().activeUid ?? 'guest';

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < _tabCount; i++) {
      _states[i].scroll.addListener(() => _onScroll(i));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _chrome = context.read<ChromeController>();
      _lastNotifyRefresh = _chrome!.notificationsRefreshCount;
      _chrome!.addListener(_onChromeChange);
      if (context.read<FrostedStore>().isLoggedIn) {
        unawaited(_restoreOrLoad(0));
      }
    });
  }

  @override
  void dispose() {
    _chrome?.removeListener(_onChromeChange);
    for (final s in _states) {
      s.dispose();
    }
    _dmScroll.dispose();
    super.dispose();
  }

  void _onChromeChange() {
    if (!mounted) return;
    final count = context.read<ChromeController>().notificationsRefreshCount;
    if (count == _lastNotifyRefresh) return;
    _lastNotifyRefresh = count;
    final scroll = _isDmTab ? _dmScroll : _states[_tab].scroll;
    if (scroll.hasClients && scroll.offset > 0) {
      scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
    if (_isDmTab) {
      unawaited(context.read<ImCenter>().syncNow(announce: false));
    } else {
      unawaited(_load(_tab, refresh: true));
    }
  }

  bool get _isDmTab => _tab == _dmTab;

  void _onScroll(int tab) {
    final st = _states[tab];
    if (!st.scroll.hasClients || st.loadMoreQueued) return;
    if (st.scroll.offset >= st.scroll.position.maxScrollExtent - 300 &&
        st.hasMore &&
        !st.loading &&
        !st.loadingMore) {
      st.loadMoreQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        st.loadMoreQueued = false;
        if (!mounted || !st.hasMore || st.loading || st.loadingMore) return;
        unawaited(_load(tab, refresh: false));
      });
    }
  }

  Future<void> _restoreOrLoad(int tab) async {
    final st = _states[tab];
    if (st.loadedOnce) return;
    final repo = context.read<TiebaRepo>();
    if (!repo.isLoggedIn) {
      if (mounted) {
        setState(() {
          st.items = [];
          st.loading = false;
          st.loadedOnce = true;
        });
      }
      return;
    }
    final cached = await TabSnapshotCache.instance.readNotifications(
      _accountKey,
      tab: tab,
    );
    if (!mounted) return;
    if (cached != null) {
      setState(() {
        st.items = cached.items;
        st.hasMore = cached.hasMore;
        st.loading = false;
        st.error = null;
        st.loadedOnce = true;
      });
      // 快照直接上屏，不再回源：主壳四个一级页面都靠本地快照瞬时恢复，
      // 这里补资料等于凭空多打几个请求，破坏「切页 0 网络」的约定。
      // 需要补的条目会在下一次真实拉取（下拉 / 双击底栏）时补齐。
      return;
    }
    await _load(tab, refresh: true);
  }

  Future<void> _load(int tab, {required bool refresh}) async {
    final st = _states[tab];
    final repo = context.read<TiebaRepo>();
    if (!repo.isLoggedIn) {
      setState(() {
        st.items = [];
        st.loading = false;
        st.loadedOnce = true;
      });
      return;
    }
    if (refresh) {
      setState(() {
        st.loading = st.items.isEmpty;
        st.error = null;
      });
    } else {
      setState(() => st.loadingMore = true);
    }
    try {
      final nextPage = refresh ? 1 : st.page + 1;
      final res = switch (tab) {
        0 => await repo.getReplyMe(page: nextPage),
        1 => await repo.getAgreeMe(page: nextPage),
        _ => await repo.getAtMe(page: nextPage),
      };
      if (!mounted) return;
      setState(() {
        st.items = refresh ? res.items : [...st.items, ...res.items];
        st.page = nextPage;
        st.hasMore = res.hasMore;
        st.loading = false;
        st.loadingMore = false;
        st.loadedOnce = true;
      });
      unawaited(
        TabSnapshotCache.instance.saveNotifications(
          _accountKey,
          tab: tab,
          items: st.items,
          hasMore: st.hasMore,
        ),
      );
      unawaited(_hydrate(tab));
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        st.error = cleanError(e);
        st.loading = false;
        st.loadingMore = false;
        st.loadedOnce = true;
      });
    }
  }

  /// 补全列表里缺资料的条目。
  ///
  /// `agreeme` 的字段随版本变，昵称 / 头像 / 标题经常整条都拿不到。补全分两步，
  /// 顺序很重要——因为「先显示空、再被网络回填」正是观感差的根源：
  ///
  /// 1. **先吃本地缓存**（`user_brief` / `thread_brief`）：上一轮补过的结果会
  ///    落盘，这里同步套上去，进页面第一帧就是满的；
  /// 2. **再并发补网络**：只处理仍然缺的条目，并发发出（不再一条一条排队等），
  ///    拿到的结果一边上屏一边写回缓存。
  Future<void> _hydrate(int tab) async {
    final st = _states[tab];
    if (st.hydrating) return;
    if (st.items.every((item) => !_needsHydration(item))) {
      st.filled = true;
      return;
    }
    st.hydrating = true;
    final repo = context.read<TiebaRepo>();

    try {
      // ---- 第一步：本地缓存先行 ----
      final applied = await _applyLocalCaches(tab, repo);
      if (!mounted) return;
      if (applied) {
        setState(() {});
        st.filled = st.items.every((item) => !_needsHydration(item));
        if (st.filled) return;
      }

      // ---- 第二步：并发补网络 ----
      final pending = <int>[
        for (var i = 0; i < st.items.length; i++)
          if (_needsHydration(st.items[i])) i,
      ].take(_hydrateBatch).toList();
      if (pending.isEmpty) {
        st.filled = true;
        return;
      }

      // 一次拼好任务表：同一 uid / 同一 threadId 只发一个请求。
      final uids = <int>{};
      final tids = <int>{};
      for (final index in pending) {
        final item = st.items[index];
        if (item.userId > 0 &&
            (item.userName.isEmpty || item.userPortrait.isEmpty)) {
          uids.add(item.userId);
        }
        final tid = item.threadId > 0 ? item.threadId : item.postId;
        if (tid > 0 && (item.title.isEmpty || item.forumName.isEmpty)) {
          tids.add(tid);
        }
      }
      final userFutures = {
        for (final uid in uids)
          uid: repo.getUserBrief(uid),
      };
      final threadFutures = {
        for (final tid in tids)
          tid: _loadThreadBrief(repo, tid),
      };
      // 全部并行等待，而不是 for 循环里逐条 await。
      final users = <int, TiebaUser?>{
        for (final e in userFutures.entries) e.key: await e.value,
      };
      final threads = <int, TiebaThread?>{
        for (final e in threadFutures.entries) e.key: await e.value,
      };
      if (!mounted) return;

      final hydrated = <int, NotificationItem>{};
      for (final index in pending) {
        if (index >= st.items.length) continue;
        final base = st.items[index];
        var next = _fill(base, users[base.userId], threads[_threadKeyOf(base)]);
        if (!identical(next, base)) hydrated[index] = next;
      }

      if (hydrated.isNotEmpty) {
        setState(() {
          final list = List<NotificationItem>.of(st.items);
          for (final entry in hydrated.entries) {
            if (entry.key < list.length) list[entry.key] = entry.value;
          }
          st.items = list;
        });
      }
      st.filled = st.items.every((item) => !_needsHydration(item));

      // 结果一起落两处：一屏快照（下次冷启动直接是满的）与补全缓存（跨刷新复用）。
      unawaited(_persist(tab, repo));
    } on Object {
      // 补全只是锦上添花，失败保持原样。
    } finally {
      st.hydrating = false;
      st.hydrateOnce = true;
    }
  }

  /// 把磁盘里的补全缓存套到当前列表上；返回是否有条目被改动。
  Future<bool> _applyLocalCaches(int tab, TiebaRepo repo) async {
    final st = _states[tab];
    // 换号就整份重来：缓存 key 是账号，拿别人的名字套上去比空着更糟。
    if (_briefAccountKey != _accountKey) {
      _briefAccountKey = _accountKey;
      _userBriefDisk = null;
      _threadBriefDisk = null;
    }
    var users = _userBriefDisk;
    var threads = _threadBriefDisk;
    if (users == null) {
      users = await TabSnapshotCache.instance.readUserBriefCache(_accountKey);
      _userBriefDisk = users;
      for (final e in users.entries) {
        repo.primeUserBrief(e.key, name: e.value.name, portrait: e.value.portrait);
      }
    }
    if (threads == null) {
      threads = await TabSnapshotCache.instance.readThreadBriefCache(_accountKey);
      _threadBriefDisk = threads;
    }
    if (!mounted) return false;

    var changed = false;
    final list = List<NotificationItem>.of(st.items);
    for (var i = 0; i < list.length; i++) {
      final uid = list[i].userId;
      final tid = _threadKeyOf(list[i]);
      final user = uid > 0 ? users[uid] : null;
      final thread = tid > 0 ? threads[tid] : null;
      if (user == null && thread == null) continue;
      final briefUser = user == null
          ? null
          : TiebaUser(id: uid, nameShow: user.name, portrait: user.portrait);
      final briefThread = thread == null
          ? null
          : TiebaThread(
              id: tid,
              threadId: tid,
              title: thread.title,
              forumName: thread.forum,
              abstractText: thread.abstract,
              firstPostId: thread.abstract.isEmpty ? 0 : 1,
            );
      final next = _fill(list[i], briefUser, briefThread);
      if (!identical(next, list[i])) {
        list[i] = next;
        changed = true;
      }
    }
    if (changed) st.items = list;
    return changed;
  }

  /// 用已知的资料 / 帖子信息填一条通知，缺什么填什么。
  static NotificationItem _fill(
    NotificationItem base,
    TiebaUser? user,
    TiebaThread? thread,
  ) {
    var next = base;
    if (user != null) {
      final resolvedName = user.nameShow.isNotEmpty ? user.nameShow : user.name;
      if (next.userName.isEmpty && resolvedName.isNotEmpty) {
        next = next.copyWith(userName: resolvedName);
      }
      if (next.userPortrait.isEmpty && user.portrait.isNotEmpty) {
        next = next.copyWith(userPortrait: user.portrait);
      }
    }
    if (thread != null) {
      if (next.title.isEmpty) {
        final title = thread.displayTitle;
        if (title.isNotEmpty) next = next.copyWith(title: title);
      }
      if (next.forumName.isEmpty && thread.forumName.isNotEmpty) {
        next = next.copyWith(forumName: thread.forumName);
      }
      if (next.quoteContent.isEmpty) {
        final abstract = _abstractOf(thread);
        if (abstract.isNotEmpty) next = next.copyWith(quoteContent: abstract);
      }
    }
    return next;
  }

  /// 通知指向的帖子 id：优先 threadId，退回 postId。
  static int _threadKeyOf(NotificationItem item) =>
      item.threadId > 0 ? item.threadId : item.postId;

  /// 落盘：一屏快照 + 补全缓存。
  Future<void> _persist(int tab, TiebaRepo repo) async {
    final st = _states[tab];
    await TabSnapshotCache.instance.saveNotifications(
      _accountKey,
      tab: tab,
      items: st.items,
      hasMore: st.hasMore,
    );
    final users = <int, ({String name, String portrait})>{};
    for (final item in st.items) {
      final uid = item.userId;
      if (uid <= 0) continue;
      final cached = repo.userBriefCache[uid];
      final name = item.userName.isNotEmpty
          ? item.userName
          : (cached == null ? '' : cached.nameShow);
      final portrait = item.userPortrait.isNotEmpty
          ? item.userPortrait
          : (cached?.portrait ?? '');
      if (name.isEmpty && portrait.isEmpty) continue;
      users[uid] = (name: name, portrait: portrait);
    }
    if (users.isNotEmpty) {
      _userBriefDisk = null; // 下次重新读，认这次的新值
      await TabSnapshotCache.instance.saveUserBriefCache(_accountKey, users);
    }
    final threads = <int, ({String title, String forum, String abstract})>{};
    for (final item in st.items) {
      final tid = _threadKeyOf(item);
      if (tid <= 0 || item.title.isEmpty) continue;
      threads[tid] = (
        title: item.title,
        forum: item.forumName,
        abstract: item.quoteContent,
      );
    }
    if (threads.isNotEmpty) {
      _threadBriefDisk = null;
      await TabSnapshotCache.instance.saveThreadBriefCache(_accountKey, threads);
    }
  }

  static bool _needsHydration(NotificationItem item) {
    if (item.userId > 0 &&
        (item.userName.isEmpty || item.userPortrait.isEmpty)) {
      return true;
    }
    return (item.threadId > 0 || item.postId > 0) &&
        (item.title.isEmpty || item.forumName.isEmpty);
  }

  /// 只取标题/吧名/摘要，不落浏览历史（不是用户点进去的）。
  Future<TiebaThread?> _loadThreadBrief(TiebaRepo repo, int threadId) async {
    try {
      final res = await repo.api.pbPage(threadId: threadId, page: 1);
      final thread = res.thread;
      return thread.effectiveId > 0 ? thread : null;
    } on Object {
      return null;
    }
  }

  /// 首楼正文作为「被赞内容」的摘要，压成一行。
  static String _abstractOf(TiebaThread thread) {
    final raw = thread.firstPostId > 0 ? thread.abstractText : '';
    final text = raw.trim();
    if (text.isEmpty) return '';
    final flat = text.replaceAll(RegExp(r'\s+'), ' ');
    return flat.length <= 80 ? flat : '${flat.substring(0, 80)}…';
  }

  void _switchTab(int next) {
    if (next == _tab) return;
    setState(() => _tab = next);
    context.read<ChromeController>().setHidden(false);
    if (!context.read<FrostedStore>().isLoggedIn) return;
    if (next == _dmTab) {
      unawaited(context.read<ImCenter>().ensureConnected(syncAfterConnect: true));
    } else if (!_states[next].loadedOnce) {
      unawaited(_restoreOrLoad(next));
    }
  }

  Widget _buildTab(
    BuildContext context,
    int tab,
    bool isLoggedIn,
    double top,
    double bottom,
  ) {
    if (!isLoggedIn) {
      return FrostedEmpty(
        title: '登录后查看消息通知',
        message: '查看回复我、赞我的帖子、楼中楼与 @提及',
        icon: FrostedGlyphs.bell,
        action: FilledButton(
          onPressed: () => openLogin(context),
          child: const Text('登录贴吧'),
        ),
      );
    }
    final st = _states[tab];
    if (!st.loadedOnce && !st.loading && st.items.isEmpty) {
      return const SizedBox.shrink();
    }
    if (st.loading && st.items.isEmpty) {
      return const FrostedLoading(label: '加载消息中...');
    }
    if (st.error != null && st.items.isEmpty) {
      return FrostedEmpty(
        title: '加载消息失败',
        message: st.error,
        icon: FrostedGlyphs.bell,
        action: FilledButton(
          onPressed: () => _load(tab, refresh: true),
          child: const Text('重试'),
        ),
      );
    }
    if (st.items.isEmpty) {
      final kind = kindOf(tab);
      return FrostedEmpty(
        title: switch (kind) {
          NoticeKind.like => '还没有人赞过你',
          NoticeKind.at => '还没有人 @你',
          NoticeKind.reply => '暂无新回复',
        },
        message: switch (kind) {
          NoticeKind.like => '有人赞你的帖子时会显示在这里',
          NoticeKind.at => '有人在帖子里 @你时会显示在这里',
          NoticeKind.reply => '有新回复时会显示在这里',
        },
        icon: switch (kind) {
          NoticeKind.like => FrostedGlyphs.thumbUp,
          NoticeKind.at => FrostedGlyphs.at,
          NoticeKind.reply => FrostedGlyphs.comment,
        },
      );
    }
    final kind = kindOf(tab);
    return ListView.separated(
      controller: st.scroll,
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      padding: EdgeInsets.fromLTRB(14, top + 8, 14, bottom),
      itemCount: st.items.length + (st.loadingMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, idx) {
        if (idx >= st.items.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: FrostedLoading(),
          );
        }
        final item = st.items[idx];
        final notice = NoticeItem.fromNotification(item, kind);
        // 还缺字段、补全又没跑完时画骨架，别让卡片先空一块再填上。
        final pending =
            !st.filled &&
            (st.hydrating || !st.hydrateOnce) &&
            _needsHydration(item);
        return NoticeCard(
          item: item,
          // 分栏里已经知道是哪一类，标题下的那半句仍带上，读屏时更清楚。
          action: kind.action,
          kind: kind,
          pending: pending,
          onTap: () {
            // 在消息页读过的，通知中心就不再算未读。
            if (notice != null) {
              context.read<NoticeCenter>().markSeen(notice.id);
            }
            openThread(
              context,
              threadId: item.threadId,
              forumName: item.forumName,
              postId: item.postId > 0 ? item.postId : null,
              initialTitle: item.title,
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final chrome = context.read<ChromeController>();
    final isLoggedIn = context.select<FrostedStore, bool>((s) => s.isLoggedIn);
    final unreadDm = context.select<ImCenter, int>((c) => c.totalUnreadCount);
    final top = pageTopInset(context);
    final bottom = pageBottomInset(context);
    final dmLabel = unreadDm > 0
        ? '私信 ${unreadDm > 99 ? "99+" : unreadDm}'
        : '私信';
    // 四段比原来的三段宽，但顶栏右侧还可能挂着两个私信动作按钮：
    // 按屏宽收一下，窄屏不至于把胶囊挤出顶栏。
    final segmentsWidth = (MediaQuery.sizeOf(context).width - 140).clamp(
      180.0,
      320.0,
    );

    return PrismScaffold(
      bar: FrostedAppBar(
        bindChrome: true,
        title: SizedBox(
          width: segmentsWidth,
          child: FrostedSegmentedControl<int>(
            value: _tab,
            onChanged: _switchTab,
            glass: true,
            segments: [..._segments, (_dmTab, dmLabel)],
          ),
        ),
        actions: _isDmTab && isLoggedIn
            ? [
                IconButton(
                  onPressed: () =>
                      unawaited(showNewPrivateMessagePicker(context)),
                  tooltip: '发起私信',
                  icon: const GlyphIcon(FrostedGlyphs.add, size: 22),
                ),
                IconButton(
                  onPressed: () => unawaited(openPrivateMessagesWeb(context)),
                  tooltip: '网页版私信',
                  icon: const GlyphIcon(FrostedGlyphs.openExternal, size: 19),
                ),
              ]
            : const [],
      ),
      body: ChromeScrollListener(
        onHiddenChanged: chrome.setHidden,
        enabled: context.select<FrostedSettings, bool>(
          (s) => s.chromeHidesOnScroll,
        ),
        child: FrostedRefresh(
          topInset: top,
          onRefresh: () => _isDmTab
              ? context.read<ImCenter>().syncNow(announce: false)
              : _load(_tab, refresh: true),
          // 四段之间也能左右滑动切换，与「动态」页的胶囊一致：
          // 位移跟手、边缘阻尼，纵向滚动仍交给内层列表。
          child: SwipePager(
            index: _tab,
            count: _tabCount + 1,
            onIndexChanged: _switchTab,
            child: IndexedStack(
              index: _tab,
              children: [
                for (var i = 0; i < _tabCount; i++)
                  _buildTab(context, i, isLoggedIn, top, bottom),
                PrivateMessageListView(
                  scrollController: _dmScroll,
                  isLoggedIn: isLoggedIn,
                  topInset: top,
                  bottomInset: bottom,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
