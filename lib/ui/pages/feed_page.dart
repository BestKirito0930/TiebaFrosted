import 'dart:async';

import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/feed_merge.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/settings.dart';
import '../../data/store.dart';
import '../../data/tab_cache.dart';
import '../chrome.dart';
import '../routes.dart';
import '../scroll_anchor.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';
import '../widgets/last_read_divider.dart';
import '../widgets/press_scale.dart';
import '../widgets/refresh.dart';
import '../widgets/segmented_capsule.dart';
import '../widgets/skeleton.dart';
import '../widgets/swipe_pager.dart';
import '../widgets/thread_card.dart';
import 'explore_page.dart';

/// 动态页：原首页的「推荐」与「关注」两条流合并到底栏一格，顶栏分段切换。
///
/// 顶栏分段之外还能左右滑动切页（可在「设置 → 互动与习惯」关掉）；双击底栏「动态」
/// 会把当前那条流刷新并回到顶部。
///
/// 刷新时保留已经加载过的旧帖：新抓到的帖子排在上方，旧帖第一条前面画
/// 「上次刷到这里」分隔线；没有抓到新帖时保留旧列表并收起分隔线。
class FeedPage extends StatefulWidget {
  const FeedPage({super.key});

  @override
  State<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<FeedPage> with WidgetsBindingObserver {
  static const _tabs = ['推荐', '关注', '热榜'];

  /// 续看锚点与列表快照同槽（见 [TabSnapshotCache]），推荐 / 关注各一套。
  static const String _recSlot = 'feed_rec';
  static const String _concernSlot = 'feed_concern';

  /// 停手多久才把位置写盘：滚动过程中每帧都读列表几何太费，停稳再记一次就够。
  static const Duration _anchorSaveDelay = Duration(milliseconds: 500);

  /// 续看落点的估算步长。`ListView.separated` 的子项高度约等于「卡片 + 10 的
  /// 分隔条」的一半，取 110：用默认的 320 会一路顶到 maxScrollExtent，深处那
  /// 一张只能靠每轮的实际平均高度往回退，24 轮退不到（长列表尤其明显）。
  static const double _anchorItemEstimate = 110;

  final ScrollController _recScroll = ScrollController();
  final ScrollController _concernScroll = ScrollController();
  final GlobalKey<ExploreViewState> _exploreKey = GlobalKey<ExploreViewState>();
  ChromeController? _chrome;
  FrostedSettings? _settings;
  int _lastDefaultFeedTab = 0;
  int _tab = 0; // 0 = 推荐, 1 = 关注, 2 = 热榜
  bool _exploreMounted = false;
  int _lastFeedRefresh = 0;
  bool _wentBackground = false;

  // 推荐流
  List<TiebaThread> _recThreads = [];
  bool _recLoading = false;
  bool _recLoadingMore = false;
  bool _recLoadedOnce = false;
  int _recLastRefreshMs = 0;
  String? _recError;
  int _recPage = 1;

  /// 续看：是否已经尝试过恢复位置（只尝试一次）、要画「上次刷到这里」的那条帖子。
  bool _recAnchorRestored = false;
  String? _recMarkerId;

  /// 恢复落点期间会连续 jumpTo，这期间别把中间位置当成用户停手的位置写盘。
  bool _restoringRecScroll = false;
  Timer? _recAnchorTimer;

  // 关注流
  List<TiebaThread> _concernThreads = [];
  bool _concernLoading = false;
  bool _concernLoadingMore = false;
  String? _concernError;
  String _concernPageTag = '';
  int _concernLastUnix = 0;
  bool _concernHasMore = true;
  bool _concernLoadedOnce = false;
  bool _concernAnchorRestored = false;
  String? _concernMarkerId;
  bool _restoringConcernScroll = false;
  Timer? _concernAnchorTimer;

  String get _accountKey => context.read<FrostedStore>().activeUid ?? 'guest';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _settings = context.read<FrostedSettings>();
    _lastDefaultFeedTab = _settings!.defaultFeedTab.clamp(0, 2);
    _tab = _lastDefaultFeedTab;
    _settings!.addListener(_onSettingsChange);
    if (_tab == 2) _exploreMounted = true;
    _recScroll.addListener(_onRecScrollNearBottom);
    _concernScroll.addListener(_onConcernScrollNearBottom);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _chrome = context.read<ChromeController>();
      _lastFeedRefresh = _chrome!.feedRefreshCount;
      _chrome!.addListener(_onChromeChange);
      if (_tab == 0) {
        unawaited(_restoreOrLoadRec());
      } else if (_tab == 1) {
        unawaited(_restoreOrLoadConcern());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings?.removeListener(_onSettingsChange);
    _chrome?.removeListener(_onChromeChange);
    _recAnchorTimer?.cancel();
    _concernAnchorTimer?.cancel();
    _recScroll.dispose();
    _concernScroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wentBackground = true;
      return;
    }
    if (state == AppLifecycleState.resumed && _wentBackground) {
      _wentBackground = false;
      if (!mounted || !_recLoadedOnce || _recLoading || _recLoadingMore) return;
      final policy = _settings?.feedAutoRefresh ?? FeedAutoRefresh.off;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (policy.isStale(lastUpdatedMs: _recLastRefreshMs, nowMs: nowMs)) {
        unawaited(_loadRec(refresh: true, scrollToTopOnSuccess: true));
      }
    }
  }

  void _onSettingsChange() {
    if (!mounted) return;
    final nextDefault = _settings!.defaultFeedTab.clamp(0, 2);
    if (nextDefault == _lastDefaultFeedTab) return;
    _lastDefaultFeedTab = nextDefault;
    _switchTab(nextDefault);
  }

  Future<void> _restoreOrLoadRec() async {
    if (_recLoadedOnce) return;
    final cached = await TabSnapshotCache.instance.readFeedRecWithMeta(
      _accountKey,
    );
    if (!mounted) return;
    if (cached != null) {
      setState(() {
        _recThreads = cached.items;
        _recLastRefreshMs = cached.savedAt;
        _recLoading = false;
        _recError = null;
        _recLoadedOnce = true;
      });
      final policy = _settings?.feedAutoRefresh ?? FeedAutoRefresh.off;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (policy.isStale(lastUpdatedMs: cached.savedAt, nowMs: nowMs)) {
        unawaited(_loadRec(refresh: true, scrollToTopOnSuccess: true));
      } else {
        // 马上会自动刷新到最新，就别先按旧锚点滚一次再被拉回顶部。
        _maybeRestoreRecAnchor();
      }
      return;
    }
    await _loadRec(refresh: true);
  }

  Future<void> _restoreOrLoadConcern() async {
    if (_concernLoadedOnce) return;
    final repo = context.read<TiebaRepo>();
    if (!repo.isLoggedIn) {
      setState(() {
        _concernThreads = [];
        _concernLoading = false;
        _concernLoadedOnce = true;
      });
      return;
    }
    final cached = await TabSnapshotCache.instance.readFeedConcern(_accountKey);
    if (!mounted) return;
    if (cached != null) {
      setState(() {
        _concernThreads = cached.threads;
        _concernPageTag = cached.pageTag;
        _concernLastUnix = cached.requestUnix;
        _concernHasMore = cached.hasMore;
        _concernLoading = false;
        _concernError = null;
        _concernLoadedOnce = true;
      });
      _maybeRestoreConcernAnchor();
      return;
    }
    await _loadConcern(refresh: true);
  }

  void _onChromeChange() {
    if (!mounted) return;
    final count = context.read<ChromeController>().feedRefreshCount;
    if (count == _lastFeedRefresh) return;
    _lastFeedRefresh = count;
    if (_tab == 2) {
      unawaited(_exploreKey.currentState?.scrollToTopAndReload());
      return;
    }
    final activeScroll = _tab == 0 ? _recScroll : _concernScroll;
    if (activeScroll.hasClients && activeScroll.offset > 0) {
      activeScroll.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
    unawaited(_refreshCurrentTab());
  }

  bool _recLoadMoreQueued = false;
  bool _concernLoadMoreQueued = false;

  void _onRecScrollNearBottom() {
    _scheduleRecAnchorSave();
    if (!_recScroll.hasClients || _recLoadMoreQueued) return;
    final max = _recScroll.position.maxScrollExtent;
    if (max <= 0 || _recScroll.offset < max - 360) return;
    if (_tab == 0 && !_recLoading && !_recLoadingMore) {
      _recLoadMoreQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _recLoadMoreQueued = false;
        if (!mounted || _tab != 0 || _recLoading || _recLoadingMore) return;
        unawaited(_loadRec(refresh: false));
      });
    }
  }

  void _onConcernScrollNearBottom() {
    _scheduleConcernAnchorSave();
    if (!_concernScroll.hasClients || _concernLoadMoreQueued) return;
    final max = _concernScroll.position.maxScrollExtent;
    if (max <= 0 || _concernScroll.offset < max - 360) return;
    if (_tab == 1 &&
        _concernHasMore &&
        !_concernLoading &&
        !_concernLoadingMore) {
      _concernLoadMoreQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _concernLoadMoreQueued = false;
        if (!mounted ||
            _tab != 1 ||
            !_concernHasMore ||
            _concernLoading ||
            _concernLoadingMore) {
          return;
        }
        unawaited(_loadConcern(refresh: false));
      });
    }
  }

  Future<void> _refreshCurrentTab() async {
    switch (_tab) {
      case 0:
        await _loadRec(refresh: true);
      case 1:
        await _loadConcern(refresh: true);
      case 2:
        await _exploreKey.currentState?.reload();
    }
  }

  // ---- 续看：「上次刷到这里」分隔条 + 回到上次停下的位置 ----
  //
  // 两条流各记各的：位置、分隔条、防抖计时器、恢复标记全部成对出现，
  // 切分段时不会把一条流的分隔条画到另一条上。

  /// 停手 500ms 再写盘；滚动途中只重置计时器，不读列表几何。
  void _scheduleRecAnchorSave() {
    _recAnchorTimer?.cancel();
    _recAnchorTimer = Timer(_anchorSaveDelay, _saveRecAnchor);
  }

  void _scheduleConcernAnchorSave() {
    _concernAnchorTimer?.cancel();
    _concernAnchorTimer = Timer(_anchorSaveDelay, _saveConcernAnchor);
  }

  /// 记下推荐流此刻停在哪一条：`effectiveId` + 项内已卷走的像素。
  void _saveRecAnchor() {
    if (!mounted || _restoringRecScroll) return;
    // 空列表、还没加载完、或者列表根本没挂上，都没有可信的位置。
    if (!_recLoadedOnce || _recThreads.isEmpty) return;
    if (!_recScroll.hasClients) return;
    final pos = firstVisibleAnchor(_recScroll);
    if (pos == null) return;
    final anchor = _anchorAt(_recThreads, pos.index, pos.offset);
    if (anchor == null) return;
    unawaited(
      TabSnapshotCache.instance.saveFeedAnchor(
        _accountKey,
        slot: _recSlot,
        id: anchor.id,
        offset: anchor.offset,
      ),
    );
  }

  void _saveConcernAnchor() {
    if (!mounted || _restoringConcernScroll) return;
    if (!_concernLoadedOnce || _concernThreads.isEmpty) return;
    if (!_concernScroll.hasClients) return;
    final pos = firstVisibleAnchor(_concernScroll);
    if (pos == null) return;
    final anchor = _anchorAt(_concernThreads, pos.index, pos.offset);
    if (anchor == null) return;
    unawaited(
      TabSnapshotCache.instance.saveFeedAnchor(
        _accountKey,
        slot: _concernSlot,
        id: anchor.id,
        offset: anchor.offset,
      ),
    );
  }

  /// 把 [firstVisibleAnchor] 给的 sliver 子项下标换算成「哪条帖子 + 项内偏移」。
  ///
  /// `ListView.separated` 的子项下标把分隔条也算进去：第 k 条帖子是第 2k 个
  /// 子项，分隔条自己占奇数位。落在分隔条上时用户还没读完的其实是下一条，
  /// 而且它的开头还没卷出去，偏移按 0 记。滑到底时首条可见项可能是「加载更多」
  /// 那一条，退回最后一条帖子。
  static ({String id, int offset})? _anchorAt(
    List<TiebaThread> threads,
    int sliverIndex,
    double offset,
  ) {
    if (threads.isEmpty) return null;
    final index = (sliverIndex + 1) ~/ 2;
    if (index >= threads.length) {
      final lastId = threads.last.effectiveId.toString();
      return lastId.isEmpty ? null : (id: lastId, offset: 0);
    }
    final id = threads[index].effectiveId.toString();
    if (id.isEmpty) return null;
    return (id: id, offset: sliverIndex.isEven ? offset.round() : 0);
  }

  /// 列表第一次渲染出条目后再去恢复位置：那时才会有真实的子项几何。
  void _maybeRestoreRecAnchor() {
    if (_recAnchorRestored) return;
    if (!_recLoadedOnce || _recThreads.isEmpty) return;
    _recAnchorRestored = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_restoreRecAnchor());
    });
  }

  void _maybeRestoreConcernAnchor() {
    if (_concernAnchorRestored) return;
    if (!_concernLoadedOnce || _concernThreads.isEmpty) return;
    _concernAnchorRestored = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_restoreConcernAnchor());
    });
  }

  Future<void> _restoreRecAnchor() async {
    final anchor = await TabSnapshotCache.instance.readFeedAnchor(
      _accountKey,
      slot: _recSlot,
    );
    if (!mounted || anchor == null) return;
    final index = _recThreads.indexWhere(
      (t) => t.effectiveId.toString() == anchor.id,
    );
    // 帖子被过滤掉、列表换了一批：都算找不到，静默放弃，别把用户顶到列表顶上。
    if (index < 0) return;
    if (index == 0 && anchor.offset <= 0) return;
    // 分隔条贴在这一条上方，然后按「这一条的开头」落点，让分隔条露在顶端。
    setState(() => _recMarkerId = anchor.id);
    _restoringRecScroll = true;
    try {
      await restoreScrollTo(
        _recScroll,
        index * 2,
        0,
        estimatedItemHeight: _anchorItemEstimate,
      );
    } finally {
      _restoringRecScroll = false;
    }
  }

  Future<void> _restoreConcernAnchor() async {
    final anchor = await TabSnapshotCache.instance.readFeedAnchor(
      _accountKey,
      slot: _concernSlot,
    );
    if (!mounted || anchor == null) return;
    final index = _concernThreads.indexWhere(
      (t) => t.effectiveId.toString() == anchor.id,
    );
    if (index < 0) return;
    if (index == 0 && anchor.offset <= 0) return;
    setState(() => _concernMarkerId = anchor.id);
    _restoringConcernScroll = true;
    try {
      await restoreScrollTo(
        _concernScroll,
        index * 2,
        0,
        estimatedItemHeight: _anchorItemEstimate,
      );
    } finally {
      _restoringConcernScroll = false;
    }
  }

  /// 刷新成功后把锚点改写到新的第一项：下次冷启动从最新那条接着看。
  void _rewriteRecAnchor() {
    if (_recThreads.isEmpty) return;
    unawaited(
      TabSnapshotCache.instance.saveFeedAnchor(
        _accountKey,
        slot: _recSlot,
        id: _recThreads.first.effectiveId.toString(),
        offset: 0,
      ),
    );
  }

  void _rewriteConcernAnchor() {
    if (_concernThreads.isEmpty) return;
    unawaited(
      TabSnapshotCache.instance.saveFeedAnchor(
        _accountKey,
        slot: _concernSlot,
        id: _concernThreads.first.effectiveId.toString(),
        offset: 0,
      ),
    );
  }

  void _switchTab(int next) {
    if (next == _tab) return;
    setState(() {
      _tab = next;
      if (next == 2) _exploreMounted = true;
    });
    context.read<ChromeController>().setHidden(false);
    if (next == 0 && !_recLoadedOnce) {
      unawaited(_restoreOrLoadRec());
    } else if (next == 1 && !_concernLoadedOnce) {
      unawaited(_restoreOrLoadConcern());
    }
  }

  /// 横滑切页：和点分段走同一条路，只是多给一次轻震。
  void _swipeToTab(int next) {
    if (next == _tab) return;
    Haptics.selectionClick();
    _switchTab(next);
  }

  Future<void> _loadRec({
    required bool refresh,
    bool scrollToTopOnSuccess = false,
  }) async {
    if (refresh) {
      setState(() {
        _recLoading = _recThreads.isEmpty;
        _recError = null;
      });
    } else {
      setState(() => _recLoadingMore = true);
    }
    try {
      final repo = context.read<TiebaRepo>();
      final nextPage = refresh ? 1 : _recPage + 1;
      final list = await repo.getPersonalized(
        loadType: refresh ? 1 : 2,
        page: nextPage,
      );
      if (!mounted) return;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      setState(() {
        if (refresh) {
          // 保留旧帖：新帖排在前面，分隔线钉在刷新前第一条旧帖上。
          final merged = mergeRefreshedFeed(
            previous: _recThreads,
            fetched: list,
          );
          _recThreads = merged.threads;
          _recMarkerId = merged.markerId;
          _recPage = 1;
          _recLastRefreshMs = nowMs;
        } else {
          final seen = _recThreads.map((e) => e.effectiveId).toSet();
          _recThreads = [
            ..._recThreads,
            for (final t in list)
              if (seen.add(t.effectiveId)) t,
          ];
          _recPage = nextPage;
        }
        _recLoading = false;
        _recLoadingMore = false;
        _recLoadedOnce = true;
      });
      if (refresh &&
          scrollToTopOnSuccess &&
          _recScroll.hasClients &&
          _recScroll.offset > 0) {
        _restoringRecScroll = true;
        try {
          _recScroll.jumpTo(0);
        } finally {
          _restoringRecScroll = false;
        }
      }
      unawaited(
        TabSnapshotCache.instance.saveFeedRec(
          _accountKey,
          _recThreads,
          savedAtMs: _recLastRefreshMs > 0 ? _recLastRefreshMs : nowMs,
        ),
      );
      if (refresh) {
        // 顺序不能颠倒：items 那次是整份重写，先写锚点会被它覆盖掉。
        _rewriteRecAnchor();
      }
      _maybeRestoreRecAnchor();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _recError = cleanError(e);
        _recLoading = false;
        _recLoadingMore = false;
        _recLoadedOnce = true;
      });
      // 自动刷新失败时仍按旧锚点续看，别让用户从顶部重新翻一遍。
      if (!_recAnchorRestored) _maybeRestoreRecAnchor();
    }
  }

  Future<void> _loadConcern({required bool refresh}) async {
    final repo = context.read<TiebaRepo>();
    if (!repo.isLoggedIn) {
      setState(() {
        _concernThreads = [];
        _concernLoading = false;
        _concernLoadedOnce = true;
      });
      return;
    }
    if (refresh) {
      setState(() {
        _concernLoading = _concernThreads.isEmpty;
        _concernError = null;
      });
    } else {
      setState(() => _concernLoadingMore = true);
    }
    try {
      final res = await repo.getConcernFeed(
        pageTag: refresh ? '' : _concernPageTag,
        lastRequestUnix: refresh ? 0 : _concernLastUnix,
        loadType: refresh ? 1 : 2,
      );
      if (!mounted) return;
      setState(() {
        if (refresh) {
          final merged = mergeRefreshedFeed(
            previous: _concernThreads,
            fetched: res.threads,
          );
          _concernThreads = merged.threads;
          _concernMarkerId = merged.markerId;
        } else {
          final seen = _concernThreads.map((e) => e.effectiveId).toSet();
          _concernThreads = [
            ..._concernThreads,
            for (final t in res.threads)
              if (seen.add(t.effectiveId)) t,
          ];
        }
        _concernPageTag = res.pageTag;
        _concernLastUnix = res.requestUnix;
        _concernHasMore = res.hasMore && res.threads.isNotEmpty;
        _concernLoading = false;
        _concernLoadingMore = false;
        _concernLoadedOnce = true;
      });
      unawaited(
        TabSnapshotCache.instance.saveFeedConcern(
          _accountKey,
          ConcernPageResult(
            threads: _concernThreads,
            pageTag: _concernPageTag,
            hasMore: _concernHasMore,
            requestUnix: _concernLastUnix,
          ),
        ),
      );
      if (refresh) {
        _rewriteConcernAnchor();
      }
      _maybeRestoreConcernAnchor();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _concernError = cleanError(e);
        _concernLoading = false;
        _concernLoadingMore = false;
        _concernLoadedOnce = true;
      });
    }
  }

  Future<void> _handleDislike(
    TiebaThread thread,
    List<TiebaDislikeReason> reasons,
  ) async {
    final tid = thread.effectiveId;
    final clickTimeMs = DateTime.now().millisecondsSinceEpoch;
    setState(() {
      _recThreads = [
        for (final t in _recThreads)
          if (t.effectiveId != tid) t,
      ];
      if (_recMarkerId == '$tid') _recMarkerId = null;
    });
    unawaited(TabSnapshotCache.instance.saveFeedRec(_accountKey, _recThreads));
    showFrostedToast(context, '已减少此类推荐');
    final repo = context.read<TiebaRepo>();
    if (!repo.isLoggedIn) return;
    try {
      await repo.submitDislike(
        threadId: tid,
        forumId: thread.forumId,
        reasons: reasons,
        clickTimeMs: clickTimeMs,
      );
    } on Object {
      // 上报失败不回滚已隐藏卡片，避免干扰刷流体验。
    }
  }

  Future<void> _toggleAgree(List<TiebaThread> list, int index) async {
    if (!await ensureLoggedIn(context, reason: '登录后即可给帖子点赞')) return;
    if (!mounted) return;
    final thread = list[index];
    final settings = context.read<FrostedSettings>();
    if (settings.confirmBeforeLike && !thread.agree.isAgreed) {
      final ok = await showFrostedConfirm(
        context,
        title: '确认点赞',
        message: '给「${thread.displayTitle}」点赞？',
      );
      if (ok != true || !mounted) return;
    }
    final nextAgree = !thread.agree.isAgreed;
    setState(() {
      list[index] = thread.copyWith(agree: thread.agree.toggleAgree());
    });
    try {
      await context.read<TiebaRepo>().opAgree(
        threadId: thread.effectiveId,
        postId: thread.firstPostId,
        agree: nextAgree,
        objType: 3,
      );
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => list[index] = thread);
      showFrostedToast(context, cleanError(e), level: BannerLevel.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chrome = context.read<ChromeController>();
    final isLoggedIn = context.select<FrostedStore, bool>((s) => s.isLoggedIn);
    final swipeEnabled = context.select<FrostedSettings, bool>(
      (s) => s.swipeSwitchFeed,
    );

    final isTabActive =
        TickerMode.valuesOf(context).enabled && Visibility.of(context);
    return PrismScaffold(
      bar: FrostedAppBar(
        bindChrome: true,
        title: SizedBox(
          width: 228,
          child: FrostedSegmentedControl<int>(
            value: _tab,
            onChanged: _switchTab,
            glass: true,
            segments: const [(0, '推荐'), (1, '关注'), (2, '热榜')],
          ),
        ),
        actions: [
          PressScale(
            scale: 0.92,
            child: IconButton(
              onPressed: () => openSearch(context),
              tooltip: '搜索',
              icon: const GlyphIcon(FrostedGlyphs.search, size: 20),
            ),
          ),
          if (isLoggedIn)
            PressScale(
              scale: 0.92,
              child: IconButton(
                onPressed: () => runOneClickOkSign(context),
                tooltip: '一键签到',
                icon: const GlyphIcon(FrostedGlyphs.calendarCheck, size: 20),
              ),
            ),
          PressScale(
            scale: 0.92,
            child: IconButton(
              onPressed: () => openSettings(context),
              tooltip: '设置',
              icon: const GlyphIcon(FrostedGlyphs.wrench, size: 20),
            ),
          ),
        ],
      ),
      body: ChromeScrollListener(
        onHiddenChanged: (hidden) {
          // 后台恢复续看锚点或当前不在「动态」分栏时，禁止改动共享顶栏显隐，
          // 避免冷启动首屏把「首页」顶栏一起收起。
          if (!isTabActive || _restoringRecScroll || _restoringConcernScroll) {
            return;
          }
          chrome.setHidden(hidden);
        },
        enabled: context.select<FrostedSettings, bool>(
          (s) => s.chromeHidesOnScroll,
        ),
        child: FrostedRefresh(
          topInset: pageTopInset(context),
          onRefresh: _refreshCurrentTab,
          child: SwipePager(
            index: _tab,
            count: _tabs.length,
            enabled: swipeEnabled,
            onIndexChanged: _swipeToTab,
            child: IndexedStack(
              index: _tab,
              children: [
                // IndexedStack 不会自动停掉非当前分栏的 Ticker：显式按分栏包 TickerMode，
                // 让后台分栏里的内联视频随切页暂停并释放控制器。
                TickerMode(enabled: _tab == 0, child: _buildRecTab(context)),
                TickerMode(
                  enabled: _tab == 1,
                  child: _buildConcernTab(context, isLoggedIn),
                ),
                TickerMode(
                  enabled: _tab == 2,
                  child: _exploreMounted
                      ? ExploreView(key: _exploreKey)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRecTab(BuildContext context) {
    final top = pageTopInset(context);
    final bottom = pageBottomInset(context);

    if (!_recLoadedOnce && !_recLoading && _recThreads.isEmpty) {
      return const SizedBox.shrink();
    }
    if (_recLoading && _recThreads.isEmpty) {
      return FeedSkeletonList(topInset: top);
    }
    if (_recError != null && _recThreads.isEmpty) {
      return FrostedEmpty(
        title: '加载推荐失败',
        message: _recError,
        icon: FrostedGlyphs.home,
        action: FilledButton(
          onPressed: () => _loadRec(refresh: true),
          child: const Text('重试'),
        ),
      );
    }
    if (_recThreads.isEmpty) {
      return FrostedEmpty(
        title: '暂无推荐内容',
        message: '下拉刷新试试，或通过顶部搜索进入任意贴吧',
        icon: FrostedGlyphs.home,
        action: FilledButton(
          onPressed: () => _loadRec(refresh: true),
          child: const Text('刷新'),
        ),
      );
    }
    return ListView.separated(
      controller: _recScroll,
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      padding: EdgeInsets.fromLTRB(14, top + 8, 14, bottom),
      itemCount: _recThreads.length + (_recLoadingMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, idx) {
        if (idx >= _recThreads.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: FrostedLoading(),
          );
        }
        final t = _recThreads[idx];
        // 分隔条和卡片装在同一个 item 里，不额外占下标：这样锚点记的下标在
        // 「有没有分隔条」两种情况下都是同一个。外面的 Column 始终都在，
        // 只切换里面有没有分隔条，卡片的 Element 就能按 key 一直复用。
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_recMarkerId == t.effectiveId.toString())
              const LastReadDivider(),
            ThreadCard(
              key: ValueKey('rec-${t.effectiveId}'),
              thread: t,
              onTap: () => openThread(
                context,
                threadId: t.effectiveId,
                forumId: t.forumId,
                forumName: t.forumName,
                forumAvatar: t.forumAvatar,
                initialTitle: t.displayTitle,
              ),
              onLongPress: () async {
                if (await showThreadContextMenu(
                  context,
                  t,
                  onDislike: (reasons) => _handleDislike(t, reasons),
                )) {
                  unawaited(_refreshCurrentTab());
                }
              },
              onForumTap: () => openForum(context, t.forumName),
              onAuthorTap: t.author.id > 0
                  ? () => openUserProfile(
                      context,
                      uid: t.author.id,
                      portrait: t.author.portrait,
                      initialName: t.author.displayName,
                    )
                  : null,
              onAgreeTap: () => _toggleAgree(_recThreads, idx),
              onCommentTap: () => openThread(
                context,
                threadId: t.effectiveId,
                forumId: t.forumId,
                forumName: t.forumName,
                forumAvatar: t.forumAvatar,
                initialTitle: t.displayTitle,
                focusReplies: true,
              ),
              onImageTap: (imgs, i) => openThreadPreviewImages(
                context,
                thread: t,
                images: imgs,
                initialIndex: i,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildConcernTab(BuildContext context, bool isLoggedIn) {
    final top = pageTopInset(context);
    final bottom = pageBottomInset(context);

    if (!isLoggedIn) {
      return FrostedEmpty(
        title: '登录后查看关注动态',
        message: '这里将展示你关注的贴吧和吧友的最新动态',
        icon: FrostedGlyphs.follow,
        action: FilledButton(
          onPressed: () => openLogin(context),
          child: const Text('登录贴吧'),
        ),
      );
    }
    if (!_concernLoadedOnce && !_concernLoading && _concernThreads.isEmpty) {
      return const SizedBox.shrink();
    }
    if (_concernLoading && _concernThreads.isEmpty) {
      return FeedSkeletonList(topInset: top);
    }
    if (_concernError != null && _concernThreads.isEmpty) {
      return FrostedEmpty(
        title: '加载关注动态失败',
        message: _concernError,
        icon: FrostedGlyphs.follow,
        action: FilledButton(
          onPressed: () => _loadConcern(refresh: true),
          child: const Text('重试'),
        ),
      );
    }
    if (_concernThreads.isEmpty) {
      return FrostedEmpty(
        title: '暂无关注动态',
        message: '下拉刷新，或去发现页看看热门内容',
        icon: FrostedGlyphs.follow,
        action: FilledButton(
          onPressed: () => _loadConcern(refresh: true),
          child: const Text('刷新'),
        ),
      );
    }
    return ListView.separated(
      controller: _concernScroll,
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      padding: EdgeInsets.fromLTRB(14, top + 8, 14, bottom),
      itemCount: _concernThreads.length + (_concernLoadingMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, idx) {
        if (idx >= _concernThreads.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: FrostedLoading(),
          );
        }
        final t = _concernThreads[idx];
        // 与推荐流同一套写法：分隔条贴在命中那条的上方，仍算同一条 item。
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_concernMarkerId == t.effectiveId.toString())
              const LastReadDivider(),
            ThreadCard(
              key: ValueKey('concern-${t.effectiveId}'),
              thread: t,
              onTap: () => openThread(
                context,
                threadId: t.effectiveId,
                forumId: t.forumId,
                forumName: t.forumName,
                forumAvatar: t.forumAvatar,
                initialTitle: t.displayTitle,
              ),
              onLongPress: () async {
                if (await showThreadContextMenu(
                  context,
                  t,
                  onDislike: (reasons) => _handleDislike(t, reasons),
                )) {
                  unawaited(_refreshCurrentTab());
                }
              },
              onForumTap: () => openForum(context, t.forumName),
              onAuthorTap: t.author.id > 0
                  ? () => openUserProfile(
                      context,
                      uid: t.author.id,
                      portrait: t.author.portrait,
                      initialName: t.author.displayName,
                    )
                  : null,
              onAgreeTap: () => _toggleAgree(_concernThreads, idx),
              onCommentTap: () => openThread(
                context,
                threadId: t.effectiveId,
                forumId: t.forumId,
                forumName: t.forumName,
                forumAvatar: t.forumAvatar,
                initialTitle: t.displayTitle,
                focusReplies: true,
              ),
              onImageTap: (imgs, i) => openThreadPreviewImages(
                context,
                thread: t,
                images: imgs,
                initialIndex: i,
              ),
            ),
          ],
        );
      },
    );
  }
}
