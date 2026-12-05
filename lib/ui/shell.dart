import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../data/auto_sign_scheduler.dart';
import '../data/dock_tabs.dart';
import '../data/native_channels.dart';
import '../data/notice_center.dart';
import '../data/oksign_notifier.dart';
import '../data/repo.dart';
import '../data/settings.dart';
import '../data/store.dart';
import '../data/updater.dart';
import 'chrome.dart';
import 'dock_tab_ui.dart';
import 'pages/feed_page.dart';
import 'pages/home_page.dart';
import 'pages/me_page.dart';
import 'pages/notifications_page.dart';
import 'routes.dart';
import 'widgets/common.dart';
import 'widgets/remote_image.dart';

/// 应用主壳：四格页面（首页 / 动态 / 消息 / 我的）+ Prism 液态玻璃悬浮底栏。
///
/// 四格页面常驻 IndexedStack 保活（首次切换不触发重载），
/// 「首页」「动态」「消息」支持双击底栏图标回顶并手动刷新。
/// 四格的先后由「设置 → 底栏项目排序」决定，选中态按 [DockTab] 身份跟踪，
/// 因此重排后当前页不会跳到别的格子上；「设置 → 自定义显示」可以整格收起
/// 「动态」入口，此时底栏只剩三格，动态信息流也不再构建。
class FrostedShell extends StatefulWidget {
  const FrostedShell({super.key});

  @override
  State<FrostedShell> createState() => _FrostedShellState();
}

class _FrostedShellState extends State<FrostedShell>
    with WidgetsBindingObserver {
  DockTab _currentTab = DockTab.home;
  final GlobalKey _dockKey = GlobalKey();
  DockTab? _lastTapTab;
  DateTime? _lastTapAt;
  Timer? _longPressTimer;
  Offset? _pressStart;
  StreamSubscription<String>? _deepLinkSub;
  StreamSubscription<NoticeNotificationPayload>? _noticeTapSub;
  NoticeCenter? _notices;
  AutoSignScheduler? _autoSign;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final settings = context.read<FrostedSettings>();
    final tabs = settings.visibleDockTabs;
    final startTab = settings.startTab;
    _currentTab = tabs.isEmpty
        ? DockTab.home
        : tabs[startTab.clamp(0, tabs.length - 1)];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // 通知中心起来以后自己排定时拉取，新通知同时接入前台横幅与系统通知栏。
      final center = context.read<NoticeCenter>();
      _notices = center
        ..onHeadsUp = _onHeadsUp
        ..onSystemNotify = _onSystemNotify
        ..onClearSystemNotices = () => unawaited(noticeNotifier.cancel());
      center.bootstrap();

      // 每日定时签到调度：同步 Android 原生闹钟并在前台兜底补签。
      _autoSign = AutoSignScheduler(
        repo: context.read<TiebaRepo>(),
        settings: context.read<FrostedSettings>(),
        store: context.read<FrostedStore>(),
        accentProvider: () => mounted ? context.colorScheme.primary : null,
        onCompleted: (_) {
          if (mounted) context.read<ChromeController>().requestHomeRefresh();
        },
      )..bootstrap();

      unawaited(_handleInitialNotificationLaunch());
      unawaited(_handleInitialDeepLink());
      unawaited(_notifyUpdateIfAny());
    });
    // 热启动点击系统通知栏跳转对应帖子或通知中心。
    _noticeTapSub = noticeNotifier.taps.listen((payload) {
      if (mounted) unawaited(_handleNoticePayload(payload));
    });
    // 冷启动走 initialLink，热启动走这条流；两者都交给同一个分发器。
    _deepLinkSub = NativeChannels.deepLinks().listen((link) {
      if (mounted) unawaited(openTiebaUrl(context, link));
    });
  }

  /// 切到后台交给 Android JobScheduler；回到前台同步后台状态并补查通知与定时签到。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    _notices?.setForeground(resumed);
    if (resumed) {
      unawaited(_autoSign?.onResume());
    }
  }

  void _onSystemNotify(List<NoticeItem> fresh) {
    if (!mounted || fresh.isEmpty) return;
    unawaited(
      noticeNotifier.showNotices(
        fresh,
        accent: context.colorScheme.primary,
        requestPermission: false,
      ),
    );
  }

  Future<void> _handleInitialNotificationLaunch() async {
    final payload = await noticeNotifier.consumeLaunchPayload();
    if (payload != null && mounted) {
      await _handleNoticePayload(payload);
    }
  }

  Future<void> _handleNoticePayload(NoticeNotificationPayload payload) async {
    if (!mounted) return;
    final center = _notices ?? context.read<NoticeCenter>();
    await center.reloadFromStorage();
    if (!mounted) return;
    if (payload.noticeId.isNotEmpty) {
      center.markSeen(payload.noticeId);
    }
    if (payload.isThread) {
      await openThread(
        context,
        threadId: payload.threadId,
        forumName: payload.forumName,
        postId: payload.postId > 0 ? payload.postId : null,
        initialTitle: payload.title,
      );
      return;
    }
    await openNoticeCenter(context);
  }

  /// 新通知：顶上弹一条 prism 横幅，点开进通知中心。
  void _onHeadsUp(List<NoticeItem> fresh) {
    if (!mounted || fresh.isEmpty) return;
    // 只在主界面（没有盖着别的页面）弹，别在图看页、登录页上面挡一层。
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final first = fresh.first;
    final text = fresh.length == 1
        ? '${first.userName} ${first.action}'
        : '${first.userName} ${first.action}，还有 ${fresh.length - 1} 条新通知';
    BannerHost.maybeOf(context)?.show(
      text,
      onTap: () {
        if (mounted) unawaited(openNoticeCenter(context));
      },
    );
  }

  /// 冷启动静默检查一次更新；有新版本就弹一条横幅（同一版本只提醒一次）。
  Future<void> _notifyUpdateIfAny() async {
    final updater = context.read<FrostedUpdater>();
    await updater.check();
    if (!mounted || !updater.hasUpdate || !updater.shouldNotify) return;
    final info = updater.latest!;
    await updater.markNotified();
    if (!mounted) return;
    showFrostedToast(
      context,
      '发现新版本 v${info.version}，可在「设置 → 检查更新」里查看',
      level: BannerLevel.info,
    );
  }

  Future<void> _handleInitialDeepLink() async {
    final link = await NativeChannels.consumeInitialDeepLink();
    if (link != null && link.isNotEmpty && mounted) {
      unawaited(openTiebaUrl(context, link));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deepLinkSub?.cancel();
    _noticeTapSub?.cancel();
    _longPressTimer?.cancel();
    _autoSign?.dispose();
    _autoSign = null;
    if (_notices?.onHeadsUp == _onHeadsUp) _notices?.onHeadsUp = null;
    if (_notices?.onSystemNotify == _onSystemNotify) {
      _notices?.onSystemNotify = null;
    }
    _notices?.onClearSystemNotices = null;
    super.dispose();
  }

  void _onDockSelected(int position) {
    context.read<ChromeController>().setHidden(false);
    final tab = _tabAt(position);
    if (tab == null || tab == _currentTab) return;
    setState(() => _currentTab = tab);
  }

  /// 底栏第 [position] 格当前装的是哪一页；顺序来自设置，随时可能变。
  DockTab? _tabAt(int position) {
    final tabs = context.read<FrostedSettings>().visibleDockTabs;
    if (position < 0 || position >= tabs.length) return null;
    return tabs[position];
  }

  void _handleDockPointerDown(PointerDownEvent event) {
    _cancelLongPress();
    final box = _dockKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return;
    _pressStart = event.position;
    final tab = _tabAt(_dockIndexAt(box.globalToLocal(event.position), box.size));
    if (tab != DockTab.me) return;
    if (!context.read<FrostedSettings>().quickSwitchAccount) return;
    if (!context.read<FrostedStore>().isLoggedIn) return;
    _longPressTimer = Timer(const Duration(milliseconds: 480), () {
      _longPressTimer = null;
      _pressStart = null;
      if (mounted) unawaited(_quickSwitchAccount());
    });
  }

  void _handleDockPointerMove(PointerMoveEvent event) {
    final start = _pressStart;
    if (start == null) return;
    if ((event.position - start).distance > 12) _cancelLongPress();
  }

  void _cancelLongPress() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
    _pressStart = null;
  }

  void _handleDockPointerUp(PointerUpEvent event) {
    _cancelLongPress();
    final box = _dockKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return;
    final position = _dockIndexAt(box.globalToLocal(event.position), box.size);
    final tab = _tabAt(position);
    if (tab == null) return;
    // 「首页」「动态」「消息」支持双击底栏图标回顶并手动刷新，「我的」保持单击切页。
    if (tab == DockTab.me) {
      _lastTapTab = null;
      return;
    }
    final now = DateTime.now();
    final lastAt = _lastTapAt;
    if (_lastTapTab == tab &&
        lastAt != null &&
        now.difference(lastAt) <= const Duration(milliseconds: 320)) {
      _lastTapTab = null;
      _lastTapAt = null;
      HapticFeedback.lightImpact();
      final chrome = context.read<ChromeController>();
      chrome.setHidden(false);
      if (_currentTab != tab) {
        setState(() => _currentTab = tab);
      }
      switch (tab) {
        case DockTab.home:
          chrome.requestHomeRefresh();
        case DockTab.feed:
          chrome.requestFeedRefresh();
        case DockTab.notifications:
          chrome.requestNotificationsRefresh();
        case DockTab.me:
          break;
      }
    } else {
      _lastTapTab = tab;
      _lastTapAt = now;
    }
  }

  Future<void> _quickSwitchAccount() async {
    final store = context.read<FrostedStore>();
    final list = store.accounts;
    if (list.length < 2) {
      showFrostedToast(context, '只有一个账号，可在「设置 → 账号管理」添加更多账号');
      return;
    }
    HapticFeedback.mediumImpact();
    final activeUid = store.activeUid;
    final picked = await showFrostedChoices<String>(
      context,
      title: '快速切换账号',
      choices: [
        for (final acc in list)
          FrostedChoice(
            value: acc.uid,
            label: acc.displayName,
            subtitle: acc.uid == activeUid ? '当前账号' : 'UID ${acc.uid}',
            leading: Avatar(url: acc.portrait, size: 28),
            selected: acc.uid == activeUid,
          ),
      ],
    );
    if (picked == null || picked == activeUid || !mounted) return;
    await store.switchAccount(picked);
    if (mounted) {
      showFrostedToast(
        context,
        '已切换到 ${store.currentAccount?.displayName ?? ''}',
      );
    }
  }

  /// 每一格对应的页面；key 只跟账号走，重排不会重建页面状态。
  Widget _pageOf(DockTab tab, String accountKey) => switch (tab) {
    DockTab.home => HomePage(key: ValueKey('home-$accountKey')),
    DockTab.feed => FeedPage(key: ValueKey('feed-$accountKey')),
    DockTab.notifications => NotificationsPage(
      key: ValueKey('msg-$accountKey'),
    ),
    DockTab.me => MePage(key: ValueKey('me-$accountKey')),
  };

  int _dockIndexAt(Offset local, Size size) {
    final count = context.read<FrostedSettings>().visibleDockTabs.length;
    if (count <= 0) return -1;
    const edge = 21.0;
    const barPadding = 4.0;
    const maxBar = 360.0;
    const minLens = 84.0;
    final barWidth = math.min(size.width - edge * 2, maxBar);
    final barLeft = (size.width - barWidth) / 2;
    final span = barWidth - barPadding * 2;
    final pitch = (span - barPadding * 2) / count;
    final double itemWidth;
    final double inset;
    if (count == 1) {
      itemWidth = span;
      inset = 0;
    } else if (pitch + barPadding * 2 >= minLens) {
      itemWidth = pitch;
      inset = barPadding;
    } else {
      final lens = math.min(minLens, span);
      itemWidth = (span - lens) / (count - 1);
      inset = (lens - itemWidth) / 2;
    }
    final x = local.dx - barLeft - barPadding - inset;
    if (x < 0) return -1;
    return (x / itemWidth).floor().clamp(0, count - 1);
  }

  @override
  Widget build(BuildContext context) {
    // 仅订阅主壳关心的最小字段集合，避免进吧历史写入、无关设置调整或顶/底栏显隐触发四栏整树重建。
    final (:isLoggedIn, :accountKey, :portrait) = context
        .select<FrostedStore, ({bool isLoggedIn, String accountKey, String portrait})>(
          (s) => (
            isLoggedIn: s.isLoggedIn,
            accountKey: s.activeUid ?? 'guest',
            portrait: s.isLoggedIn ? (s.currentAccount?.portrait ?? '') : '',
          ),
        );
    final (
      :profileTabAvatar,
      :visibleTabsSig,
      :liquidGlass,
      :dockGlassStyle,
      :dockFrostAmount,
      :dockRefractionAmount,
    ) = context
        .select<
          FrostedSettings,
          ({
            bool profileTabAvatar,
            String visibleTabsSig,
            LiquidGlassLevel liquidGlass,
            DockGlassPreset dockGlassStyle,
            double dockFrostAmount,
            double dockRefractionAmount,
          })
        >(
          (s) => (
            profileTabAvatar: s.profileTabAvatar,
            visibleTabsSig: s.visibleDockTabs.map((t) => t.name).join(','),
            liquidGlass: s.liquidGlass,
            dockGlassStyle: s.dockGlassStyle,
            dockFrostAmount: s.dockFrostAmount,
            dockRefractionAmount: s.dockRefractionAmount,
          ),
        );
    final disabled = context.disableAnimations;

    final dockAvatar = profileTabAvatar && isLoggedIn ? portrait : '';
    final tabs = [
      for (final name in visibleTabsSig.split(',')) ?DockTab.byName(name),
    ];
    // 隐藏「动态」入口后可能正停在被收起的那一格上，落回第一格。
    if (tabs.isNotEmpty && !tabs.contains(_currentTab)) {
      _currentTab = tabs.first;
    }
    final selected = tabs.indexOf(_currentTab);
    final glassStyle = dockGlassStyle == DockGlassPreset.crystal
        ? NavigationDockGlassStyle.crystal(
            frost: dockFrostAmount,
            refraction: dockRefractionAmount,
          )
        : const NavigationDockGlassStyle.prism();

    return Surface(
      color: SurfaceLevel.page.colorOf(context.colorScheme),
      child: Stack(
        children: [
          Positioned.fill(
            child: BottomInsetScope(
              inset: NavigationDock.insetOf(context),
              child: IndexedStack(
                index: selected < 0 ? 0 : selected,
                children: [
                  for (final tab in tabs) _pageOf(tab, accountKey),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Selector<ChromeController, bool>(
              selector: (_, chrome) => chrome.hidden,
              builder: (context, hidden, child) => IgnorePointer(
                ignoring: hidden,
                child: FrostedSlideHidden(
                  hidden: hidden,
                  offset: const Offset(0, 1),
                  duration: disabled
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: AnimatedLiquidGlassFade(
                    opacity: hidden ? 0 : 1,
                    duration: disabled
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    child: child,
                  ),
                ),
              ),
              child: Listener(
                onPointerDown: _handleDockPointerDown,
                onPointerMove: _handleDockPointerMove,
                onPointerUp: _handleDockPointerUp,
                onPointerCancel: (_) => _cancelLongPress(),
                child: NavigationDock(
                  key: _dockKey,
                  destinations: [
                    for (final tab in tabs)
                      NavigationDockDestination(
                        glyph: tab.glyph,
                        label: tab.label,
                        icon: tab == DockTab.me && dockAvatar.isNotEmpty
                            ? Avatar(url: dockAvatar, size: 28)
                            : null,
                      ),
                  ],
                  selectedIndex: selected < 0 ? 0 : selected,
                  onSelected: _onDockSelected,
                  tintSelection:
                      liquidGlass != LiquidGlassLevel.off &&
                      dockGlassStyle == DockGlassPreset.crystal,
                  glassStyle: glassStyle,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
