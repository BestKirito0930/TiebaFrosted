import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import 'core/platform.dart';
import 'data/im_center.dart';
import 'data/im_socket.dart';
import 'data/local_db.dart';
import 'data/media_saver.dart';
import 'data/notice_center.dart';
import 'data/repo.dart';
import 'data/settings.dart';
import 'data/store.dart';
import 'data/updater.dart';
import 'ui/chrome.dart';
import 'ui/desktop_shortcuts.dart';
import 'ui/localizations.dart';
import 'ui/right_click_long_press.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

/// 桌面形态判定见 `core/platform.dart`；这里转出，页面侧照旧只 import app.dart。
export 'core/platform.dart' show frostedIsAndroid, frostedIsDesktop;

class _FrostedScrollBehavior extends ScrollBehavior {
  const _FrostedScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();
}

class TiebaFrostedApp extends StatefulWidget {
  const TiebaFrostedApp({
    super.key,
    required this.settings,
    required this.store,
    required this.db,
    required this.mediaSaver,
    required this.repo,
    required this.updater,
    this.autoConnectIm = false,
    this.imWsConnector,
  });

  final FrostedSettings settings;
  final FrostedStore store;
  final LocalDb db;
  final MediaSaver mediaSaver;
  final TiebaRepo repo;
  final FrostedUpdater updater;

  /// 冷启动时是否自动建立私信 WebSocket 长连接（生产入口 `main.dart` 开启，单测默认关闭以免外联）。
  final bool autoConnectIm;
  final ImWebSocketConnector? imWsConnector;

  @override
  State<TiebaFrostedApp> createState() => _TiebaFrostedAppState();
}

class _TiebaFrostedAppState extends State<TiebaFrostedApp> {
  final Map<String, ThemeData> _themes = {};

  /// 桌面快捷键要能返回上一页，得拿到根 Navigator。
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  Timer? _hueTimer;
  Color? _monetLight;
  Color? _monetDark;

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_syncHueTimer);
    _syncHueTimer();
    unawaited(_loadMonet());
  }

  Future<void> _loadMonet() async {
    try {
      final seeds = await DynamicColorPlugin.getSystemSeeds();
      if (!mounted || seeds == null) return;
      systemMonetLightSeed = seeds.light;
      systemMonetDarkSeed = seeds.dark;
      setState(() {
        _monetLight = seeds.light;
        _monetDark = seeds.dark;
        _themes.clear();
      });
    } on Object {
      // 非 Android 12+ 设备回退默认贴吧蓝
    }
  }

  @override
  void dispose() {
    widget.settings.removeListener(_syncHueTimer);
    _hueTimer?.cancel();
    super.dispose();
  }

  void _syncHueTimer() {
    final cycling = widget.settings.accentColor == accentHueCycle;
    if (cycling && _hueTimer == null) {
      // 间隔需明显大于 ThemeCrossFade 的 200ms 过渡，避免连续截屏互抢导致闪烁卡顿。
      _hueTimer = Timer.periodic(const Duration(milliseconds: 600), (_) {
        if (mounted) setState(() {});
      });
    } else if (!cycling && _hueTimer != null) {
      _hueTimer?.cancel();
      _hueTimer = null;
    }
  }

  ThemeData _themeFor(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final configured = widget.settings.accentColor;
    final monet = dark ? _monetDark : _monetLight;
    final argb = configured == 0 && monet != null
        ? monet.toARGB32()
        : accentArgbAt(configured, dark: dark);
    final style = widget.settings.colorStyle;
    if (configured == accentHueCycle) {
      return frostedTheme(
        brightness: brightness,
        accentArgb: argb,
        style: style,
      );
    }
    // 字体缩放由 PrismApp.textScale 独立驱动，不放进 ThemeData 缓存键，
    // 避免拖动字号滑块时触发全屏 ThemeCrossFade 截屏重绘。
    final key = '${brightness.name}-$argb-${style.index}';
    if (_themes.length > 16) _themes.clear();
    return _themes.putIfAbsent(
      key,
      () =>
          frostedTheme(brightness: brightness, accentArgb: argb, style: style),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<LocalDb>.value(value: widget.db),
        Provider<MediaSaver>.value(value: widget.mediaSaver),
        Provider<TiebaRepo>.value(value: widget.repo),
        ChangeNotifierProvider<FrostedSettings>.value(value: widget.settings),
        ChangeNotifierProvider<FrostedStore>.value(value: widget.store),
        ChangeNotifierProvider<FrostedUpdater>.value(value: widget.updater),
        // 通知中心：回复 / @提到 的未读、定时拉取与横幅都归它管；懒创建，第一次读它时才起。
        ChangeNotifierProvider<NoticeCenter>(
          create: (_) => NoticeCenter(
            repo: widget.repo,
            settings: widget.settings,
            store: widget.store,
          ),
        ),
        // 本地私信中枢：WS 长连接、收件箱增量同步、SQLite 持久化与实时横幅。
        ChangeNotifierProvider<ImCenter>(
          create: (_) => ImCenter(
            repo: widget.repo,
            store: widget.store,
            db: widget.db,
            device: widget.repo.api.device,
            wsConnector: widget.imWsConnector,
            autoConnect: widget.autoConnectIm,
          ),
        ),
        ChangeNotifierProvider<ChromeController>(
          create: (_) => ChromeController(),
        ),
      ],
      child:
          Selector<
            FrostedSettings,
            ({
              int darkMode,
              int accentColor,
              ColorStyle colorStyle,
              double fontScale,
              LiquidGlassLevel liquidGlass,
              TabletLayout tabletLayout,
              double cornerScale,
              bool reduceMotion,
            })
          >(
            selector: (_, s) => (
              darkMode: s.darkMode,
              accentColor: s.accentColor,
              colorStyle: s.colorStyle,
              fontScale: s.fontScale,
              liquidGlass: s.liquidGlass,
              // 屏幕形态变了要整棵树换骨架，所以它得在订阅里。
              tabletLayout: s.tabletLayout,
              // 圆角是一个 InheritedWidget，改它时只让读圆角的部件重建。
              cornerScale: s.cornerScale,
              // 动效开关要传进 MediaQuery，整棵树按它决定动画时长。
              reduceMotion: s.reduceMotion,
            ),
            child: const FrostedShell(),
            builder: (context, slice, shell) {
              final themeMode = switch (slice.darkMode) {
                1 => ThemeMode.light,
                2 => ThemeMode.dark,
                _ => ThemeMode.system,
              };
              final liquidGlass = switch (slice.liquidGlass) {
                LiquidGlassLevel.off => null,
                LiquidGlassLevel.standard => LiquidGlassQuality.standard,
                LiquidGlassLevel.ultra => LiquidGlassQuality.ultra,
              };
              return AppCorners(
                scale: slice.cornerScale,
                child: PrismApp(
                  title: 'TiebaFrosted',
                  navigatorKey: _navigatorKey,
                  debugShowCheckedModeBanner: false,
                  theme: _themeFor(Brightness.light),
                  darkTheme: _themeFor(Brightness.dark),
                  themeMode: themeMode,
                  textScale: slice.fontScale,
                  minTextScale: 0.85,
                  maxTextScale: 1.3,
                  liquidGlass: liquidGlass,
                  localizationsDelegates: FrostedUiLocalizations.delegates,
                  supportedLocales: const [Locale('zh', 'CN')],
                  locale: const Locale('zh', 'CN'),
                  builder: (context, child) {
                    final size = MediaQuery.sizeOf(context);
                    // 平板模式（设置 → 平板模式）决定这一棵树的**形态**：
                    // auto 交给尺寸（桌面看宽度、触屏看短边），tablet / phone 直接钉死。
                    // 弹窗口径（ViewScope.isMobile）只跟桌面有关：触屏设备无论手机还是
                    // 平板都用手机口径的弹窗，钉成平板的手机也一样，否则同一份布局会在
                    // 两种设备上长得不一样。
                    final layout = switch (slice.tabletLayout) {
                      TabletLayout.auto => AdaptiveLayout.auto,
                      TabletLayout.tablet => AdaptiveLayout.tablet,
                      TabletLayout.phone => AdaptiveLayout.phone,
                    };
                    final tablet = usesTabletLayoutFor(size, layout: layout);
                    final mobile = frostedIsDesktop ? !tablet : true;
                    final reduceMotion =
                        (MediaQuery.maybeDisableAnimationsOf(context) ??
                            false) ||
                        slice.reduceMotion;
                    // 包在 PrismApp 的 builder 里：Navigator、弹窗、底栏和所有
                    // 页面都在它下面，MediaQuery.disableAnimations 一改就一起生效。
                    final content = MediaQuery(
                      data: MediaQuery.of(
                        context,
                      ).copyWith(disableAnimations: reduceMotion),
                      child: AdaptiveLayoutScope(
                        layout: layout,
                        child: ViewScope(
                          size: size,
                          isMobile: mobile,
                          child: child ?? const SizedBox.shrink(),
                        ),
                      ),
                    );
                    if (frostedIsDesktop) {
                      // 桌面沿用 PrismApp 外层那套 BaseScrollBehavior：dragDevices
                      // 含鼠标、Scrollbar.ambient 常显。这里的手机行为（Clamping +
                      // 关掉 overscroll）会把滚动条一起吃掉。
                      return DesktopShortcuts(
                        navigatorKey: _navigatorKey,
                        child: RightClickLongPress(child: content),
                      );
                    }
                    return ScrollConfiguration(
                      behavior: const _FrostedScrollBehavior(),
                      child: content,
                    );
                  },
                  home: shell,
                ),
              );
            },
          ),
    );
  }
}
