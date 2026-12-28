import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/app.dart';
import 'package:tieba_frosted/core/device.dart';
import 'package:tieba_frosted/data/api.dart';
import 'package:tieba_frosted/data/cookie_vault.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/notice_center.dart';
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/data/updater.dart';
import 'package:tieba_frosted/ui/chrome.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/pages/settings_dock_style_page.dart';
import 'package:tieba_frosted/ui/pages/settings_page.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/common.dart';
import 'package:tieba_frosted/ui/widgets/segmented_capsule.dart';

const _size = Size(412, 915);

class _EmptyAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString('{"error_code":"0"}', 200);

  @override
  void close({bool force = false}) {}
}

Future<FrostedSettings> _settings([Map<String, Object> seed = const {}]) async {
  SharedPreferences.setMockInitialValues({'v2_welcome_shown': true, ...seed});
  final prefs = await SharedPreferences.getInstance();
  return FrostedSettings(prefs);
}

Future<FrostedSettings> _pumpApp(
  WidgetTester tester, {
  Map<String, Object> seed = const {},
}) async {
  tester.view.physicalSize = _size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final settings = await _settings(seed);
  final prefs = await SharedPreferences.getInstance();
  final db = LocalDb.inMemory();
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
  await store.init();
  final dio = Dio()..httpClientAdapter = _EmptyAdapter();
  final api = TiebaApi(
    device: TiebaDevice.ephemeral(),
    dio: dio,
    credentialProvider: () =>
        (bduss: '', stoken: '', tbs: '', uid: '', zid: '', webCookie: ''),
  );
  final mediaSaver = MediaSaver(api.rawDio);
  await tester.pumpWidget(
    TiebaFrostedApp(
      settings: settings,
      store: store,
      db: db,
      mediaSaver: mediaSaver,
      repo: TiebaRepo(
        api: api,
        store: store,
        settings: settings,
        db: db,
        mediaSaver: mediaSaver,
      ),
      updater: FrostedUpdater(prefs),
    ),
  );
  await tester.pumpAndSettle();
  return settings;
}

/// 只挂设置页本身：入口行与预览页都在这里验，不需要主壳。
Future<Widget> _settingsHost(FrostedSettings settings) async {
  final prefs = await SharedPreferences.getInstance();
  final db = LocalDb.inMemory();
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
  await store.init();
  final dio = Dio()..httpClientAdapter = _EmptyAdapter();
  final api = TiebaApi(
    device: TiebaDevice.ephemeral(),
    dio: dio,
    credentialProvider: () =>
        (bduss: '', stoken: '', tbs: '', uid: '', zid: '', webCookie: ''),
  );
  final repo = TiebaRepo(
    api: api,
    store: store,
    settings: settings,
    db: db,
    mediaSaver: MediaSaver(api.rawDio),
  );
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<FrostedSettings>.value(value: settings),
      ChangeNotifierProvider<FrostedStore>.value(value: store),
      ChangeNotifierProvider<FrostedUpdater>.value(
        value: FrostedUpdater(prefs),
      ),
      ChangeNotifierProvider<NoticeCenter>(
        create: (_) =>
            NoticeCenter(repo: repo, settings: settings, store: store),
      ),
      ChangeNotifierProvider<ChromeController>.value(value: ChromeController()),
      Provider<LocalDb>.value(value: db),
    ],
    child: MediaQuery(
      data: const MediaQueryData(size: _size),
      child: PrismApp(
        theme: frostedTheme(
          brightness: Brightness.dark,
          accentArgb: defaultAccent.toARGB32(),
          style: settings.colorStyle,
        ),
        liquidGlass: null,
        localizationsDelegates: FrostedUiLocalizations.delegates,
        supportedLocales: const [Locale('zh', 'CN')],
        locale: const Locale('zh', 'CN'),
        builder: (context, inner) => ViewScope(
          size: _size,
          isMobile: true,
          child: inner ?? const SizedBox.shrink(),
        ),
        home: const SettingsPage(),
      ),
    ),
  );
}

/// 主壳包在底栏外面那层滑出壳：只有它知道底栏此刻藏没藏。
bool _dockHidden(WidgetTester tester) {
  final docks = find.byType(NavigationDock, skipOffstage: false);
  final slide = tester.widget<FrostedSlideHidden>(
    find
        .ancestor(
          of: docks.first,
          matching: find.byType(FrostedSlideHidden, skipOffstage: false),
        )
        .first,
  );
  return slide.hidden;
}

/// 当前页顶栏自己的滑出壳（顶栏在 [FrostedAppBar] 内部再包一层）。
bool _topBarHidden(WidgetTester tester) {
  final bar = find.byType(FrostedAppBar, skipOffstage: false).first;
  final slide = tester.widget<FrostedSlideHidden>(
    find
        .descendant(
          of: bar,
          matching: find.byType(FrostedSlideHidden, skipOffstage: false),
        )
        .first,
  );
  return slide.hidden;
}

void main() {
  group('FrostedSettings 底栏样式', () {
    test('默认悬浮式，切换固定式即时生效并落盘', () async {
      final settings = await _settings();
      expect(settings.dockLayout, DockLayout.floating);
      expect(settings.navigationDockStyle, NavigationDockStyle.floating);

      await settings.setDockLayout(DockLayout.fixed);
      expect(settings.navigationDockStyle, NavigationDockStyle.fixed);
      expect(
        (await SharedPreferences.getInstance()).getInt('dock_layout'),
        DockLayout.fixed.index,
      );

      final reloaded = FrostedSettings(await SharedPreferences.getInstance());
      expect(reloaded.dockLayout, DockLayout.fixed);
      expect(reloaded.navigationDockStyle, NavigationDockStyle.fixed);
    });

    test('已存的越界值退回悬浮式', () async {
      final settings = await _settings({'dock_layout': 99});
      expect(settings.dockLayout, DockLayout.floating);
    });

    test('底栏滚动隐藏默认关闭，开关落盘', () async {
      final settings = await _settings();
      expect(settings.autoHideBottomBar, isFalse);
      expect(settings.bottomBarHidesOnScroll, isFalse);

      await settings.setAutoHideBottomBar(true);
      expect(settings.bottomBarHidesOnScroll, isTrue);
      expect(
        (await SharedPreferences.getInstance()).getBool('auto_hide_bottom_bar'),
        isTrue,
      );

      final reloaded = FrostedSettings(await SharedPreferences.getInstance());
      expect(reloaded.autoHideBottomBar, isTrue);
    });
  });

  testWidgets('固定式只留手势区，悬浮式另有 21dp 留白', (tester) async {
    late double barHeight;
    late double floatingInset;
    late double fixedInset;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: _size),
        child: Builder(
          builder: (context) {
            barHeight = NavigationDock.heightOf(context);
            floatingInset = NavigationDock.insetOf(context);
            fixedInset = NavigationDock.insetOf(
              context,
              style: NavigationDockStyle.fixed,
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(floatingInset, barHeight + 21);
    expect(fixedInset, barHeight);
  });

  group('主壳底栏外观', () {
    testWidgets('默认悬浮胶囊：左右边缘留白，没有落在格子上', (tester) async {
      final settings = await _pumpApp(tester);
      expect(settings.dockLayout, DockLayout.floating);

      final dock = tester.widget<NavigationDock>(find.byType(NavigationDock));
      expect(dock.style, NavigationDockStyle.floating);
      expect(dock.destinations.length, 4);

      final rect = tester.getRect(find.byType(NavigationDock));
      final count = dock.destinations.length;
      // 药丸两端各留 26dp（412 宽、四格 360 宽），点最边上一律落空。
      expect(
        dockIndexAt(Offset(4, rect.center.dy - rect.top), count, rect.size),
        -1,
      );
      expect(
        dockIndexAt(
          Offset(rect.width - 4, rect.center.dy - rect.top),
          count,
          rect.size,
        ),
        -1,
      );
    });

    testWidgets('切换成固定式：通栏贴住底边，四格等分整幅宽度', (tester) async {
      final settings = await _pumpApp(tester);
      await settings.setDockLayout(DockLayout.fixed);
      await tester.pumpAndSettle();

      final dock = tester.widget<NavigationDock>(find.byType(NavigationDock));
      expect(dock.style, NavigationDockStyle.fixed);

      final rect = tester.getRect(find.byType(NavigationDock));
      expect(rect.left, 0);
      expect(rect.width, _size.width);
      expect(rect.bottom, _size.height);

      final count = dock.destinations.length;
      expect(
        dockIndexAt(
          Offset(rect.width * 0.125, rect.height / 2),
          count,
          rect.size,
          style: NavigationDockStyle.fixed,
        ),
        0,
      );
      expect(
        dockIndexAt(
          Offset(rect.width * 0.875, rect.height / 2),
          count,
          rect.size,
          style: NavigationDockStyle.fixed,
        ),
        count - 1,
      );

      // 切回悬浮式仍然即时生效，格子数不变。
      await settings.setDockLayout(DockLayout.floating);
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationDock>(find.byType(NavigationDock)).style,
        NavigationDockStyle.floating,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('固定式底栏的选中胶囊会滑到新格子', (tester) async {
      final settings = await _pumpApp(tester);
      await settings.setDockLayout(DockLayout.fixed);
      await tester.pumpAndSettle();

      final dock = tester.getRect(find.byType(NavigationDock));
      const pillKey = ValueKey('dock-fixed-pill');
      final before = tester.getRect(find.byKey(pillKey));
      // 栏内左右各留 6dp，格子宽 = 药丸宽 + 两侧 5dp 内缩。
      final cell = before.width + 10;

      await tester.tapAt(Offset(dock.width * 0.625, dock.top + 30));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final mid = tester.getRect(find.byKey(pillKey));
      await tester.pumpAndSettle();
      final after = tester.getRect(find.byKey(pillKey));

      expect(mid.left, greaterThan(before.left), reason: '中途应该在往右滑');
      expect(after.left, greaterThan(mid.left), reason: '松手后落到新格子');
      expect(after.left, closeTo(before.left + cell * 2, 2));
      expect(after.width, closeTo(before.width, 6), reason: '弹簧回位后恢复原宽');
    });

    testWidgets('双击窗口更宽，轻微移动也算双击', (tester) async {
      await _pumpApp(tester);
      final chrome = Provider.of<ChromeController>(
        tester.element(find.byType(NavigationDock)),
        listen: false,
      );
      final dock = tester.getRect(find.byType(NavigationDock));
      final at = Offset(dock.width / 8, dock.top + 30);
      final before = chrome.homeRefreshCount;

      Future<void> gentleTap() async {
        final gesture = await tester.startGesture(at);
        // 真实的双击手指会偏几像素：14px 在平台的 kTouchSlop（18）以内。
        await gesture.moveBy(const Offset(14, 0));
        await gesture.up();
      }

      await gentleTap();
      await tester.pump(const Duration(milliseconds: 350));
      await gentleTap();
      await tester.pumpAndSettle();

      expect(chrome.homeRefreshCount, before + 1);
    });

    testWidgets('固定式选中胶囊带模糊背景', (tester) async {
      final settings = await _pumpApp(tester);
      await settings.setDockLayout(DockLayout.fixed);
      await tester.pumpAndSettle();

      final pill = find.byKey(const ValueKey('dock-fixed-pill'));
      expect(pill, findsOneWidget);
      expect(
        find.descendant(of: pill, matching: find.byType(BackdropFilter)),
        findsOneWidget,
      );
    });

    testWidgets('固定式底栏的格子与双击刷新照旧命中', (tester) async {
      final settings = await _pumpApp(tester);
      await settings.setDockLayout(DockLayout.fixed);
      await tester.pumpAndSettle();

      final chrome = Provider.of<ChromeController>(
        tester.element(find.byType(NavigationDock)),
        listen: false,
      );
      final rect = tester.getRect(find.byType(NavigationDock));
      final cell = rect.width / 4;
      final y = rect.top + 30;

      // 第四格「我的」：通栏等分，点格子中心就该切过去。
      await tester.tapAt(Offset(cell * 3.5, y));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<NavigationDock>(find.byType(NavigationDock))
            .selectedIndex,
        3,
      );

      // 双击第一格「首页」：回顶并手动刷新，与悬浮式同一套探针。
      final before = chrome.homeRefreshCount;
      await tester.tapAt(Offset(cell * 0.5, y));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(Offset(cell * 0.5, y));
      await tester.pumpAndSettle();
      expect(chrome.homeRefreshCount, before + 1);
    });

    testWidgets('自动隐藏底栏关着时，滚动隐藏状态不动底栏；打开后才跟着收起', (tester) async {
      final settings = await _pumpApp(tester);
      expect(settings.autoHideBottomBar, isFalse);

      final chrome = Provider.of<ChromeController>(
        tester.element(find.byType(NavigationDock)),
        listen: false,
      );
      chrome.setHidden(true);
      await tester.pumpAndSettle();
      expect(_dockHidden(tester), isFalse, reason: '开关关着，底栏常驻');

      await settings.setAutoHideBottomBar(true);
      await tester.pumpAndSettle();
      expect(_dockHidden(tester), isTrue, reason: '开关打开后跟着滚动的隐藏状态走');

      chrome.setHidden(false);
      await tester.pumpAndSettle();
      expect(_dockHidden(tester), isFalse);
    });

    testWidgets('顶栏与底栏的自动隐藏互不牵连', (tester) async {
      final settings = await _pumpApp(tester);
      final chrome = Provider.of<ChromeController>(
        tester.element(find.byType(NavigationDock)),
        listen: false,
      );

      // 只开底栏：滚深以后底栏走，顶栏留着。
      await settings.setAutoHideBars(false);
      await settings.setAutoHideBottomBar(true);
      await tester.pumpAndSettle();
      chrome.setHidden(true);
      await tester.pumpAndSettle();
      expect(_dockHidden(tester), isTrue, reason: '底栏开关开着');
      expect(_topBarHidden(tester), isFalse, reason: '顶栏开关关着，不能被带着走');

      // 只开顶栏：反过来，顶栏走、底栏留。
      await settings.setAutoHideBottomBar(false);
      await settings.setAutoHideBars(true);
      await tester.pumpAndSettle();
      expect(_topBarHidden(tester), isTrue);
      expect(_dockHidden(tester), isFalse);

      // 两只都关：都留在原位。
      await settings.setAutoHideBars(false);
      await tester.pumpAndSettle();
      expect(_topBarHidden(tester), isFalse);
      expect(_dockHidden(tester), isFalse);
    });
  });

  group('顶栏液态玻璃', () {
    testWidgets('动态页顶栏的分段胶囊背景带模糊', (tester) async {
      await _pumpApp(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationDock),
          matching: find.text('动态'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(FrostedSegmentedControl<int>),
          matching: find.byType(BackdropFilter),
        ),
        findsOneWidget,
      );
    });

    testWidgets('关闭液态玻璃时分段胶囊保持实心', (tester) async {
      await _pumpApp(tester, seed: {'liquid_glass': 0});
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationDock),
          matching: find.text('动态'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(FrostedSegmentedControl<int>),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
    });

    testWidgets('开启液态玻璃时顶栏与底栏共用同一套玻璃', (tester) async {
      await _pumpApp(tester, seed: {'top_bar_glass_edge': true});

      final topGlass = find.descendant(
        of: find.byType(FrostedAppBar),
        matching: find.byType(LiquidGlass),
      );
      final dockGlass = find.descendant(
        of: find.byType(NavigationDock),
        matching: find.byType(LiquidGlass),
      );
      expect(topGlass, findsOneWidget);
      expect(dockGlass, findsOneWidget);
      expect(
        tester.widget<LiquidGlass>(topGlass).style,
        tester.widget<LiquidGlass>(dockGlass).style,
        reason: '同一档位、同一磨砂与折射',
      );
    });

    testWidgets('顶栏默认无描边，底栏仍保留边缘玻璃', (tester) async {
      await _pumpApp(tester);
      final top = tester
          .widget<LiquidGlass>(
            find.descendant(
              of: find.byType(FrostedAppBar),
              matching: find.byType(LiquidGlass),
            ),
          )
          .style;
      final dock = tester
          .widget<LiquidGlass>(
            find.descendant(
              of: find.byType(NavigationDock),
              matching: find.byType(LiquidGlass),
            ),
          )
          .style;
      expect(top.rim, 0);
      expect(top.refraction, 0);
      expect(top.diagonalRim, 0);
      expect(dock.refraction, greaterThan(0), reason: '底栏的胶囊边缘不受影响');
    });

    test('顶栏玻璃描边默认关，开关落盘', () async {
      final settings = await _settings();
      expect(settings.topBarGlassEdge, isFalse);

      await settings.setTopBarGlassEdge(true);
      expect(settings.topBarGlassEdge, isTrue);
      expect(
        (await SharedPreferences.getInstance()).getBool('top_bar_glass_edge'),
        isTrue,
      );

      final reloaded = FrostedSettings(await SharedPreferences.getInstance());
      expect(reloaded.topBarGlassEdge, isTrue);
    });

    testWidgets('关闭液态玻璃时顶栏退回原来的模糊底', (tester) async {
      await _pumpApp(tester, seed: {'liquid_glass': 0});
      expect(
        find.descendant(
          of: find.byType(FrostedAppBar),
          matching: find.byType(LiquidGlass),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(FrostedAppBar),
          matching: find.byType(FrostedBlurBar),
        ),
        findsOneWidget,
      );
    });

    testWidgets('关掉顶栏毛玻璃模糊时不再上玻璃', (tester) async {
      await _pumpApp(tester, seed: {'blur_effects': false});
      expect(
        find.descendant(
          of: find.byType(FrostedAppBar),
          matching: find.byType(LiquidGlass),
        ),
        findsNothing,
      );
    });

    testWidgets('顶栏固定为直角，不受全局圆角影响', (tester) async {
      await _pumpApp(tester);
      final glass = tester.widget<LiquidGlass>(
        find.descendant(
          of: find.byType(FrostedAppBar),
          matching: find.byType(LiquidGlass),
        ),
      );
      expect(glass.borderRadius, BorderRadius.zero);
    });
  });

  group('界面动效', () {
    test('默认开启动效，关闭后落盘', () async {
      final settings = await _settings();
      expect(settings.reduceMotion, isFalse);

      await settings.setReduceMotion(true);
      expect(settings.reduceMotion, isTrue);
      expect(
        (await SharedPreferences.getInstance()).getBool('reduce_motion'),
        isTrue,
      );

      final reloaded = FrostedSettings(await SharedPreferences.getInstance());
      expect(reloaded.reduceMotion, isTrue);
    });

    testWidgets('减少动效会写入 MediaQuery.disableAnimations', (tester) async {
      final settings = await _pumpApp(tester, seed: {'reduce_motion': true});
      expect(
        MediaQuery.disableAnimationsOf(
          tester.element(find.byType(NavigationDock)),
        ),
        isTrue,
      );

      await settings.setReduceMotion(false);
      await tester.pumpAndSettle();
      expect(
        MediaQuery.disableAnimationsOf(
          tester.element(find.byType(NavigationDock)),
        ),
        isFalse,
      );
    });

    testWidgets('减少动效时页面推入没有转场', (tester) async {
      await _pumpApp(tester, seed: {'reduce_motion': true});
      await tester.tap(find.byTooltip('设置'));
      await tester.pump();

      final page = tester.getRect(find.byType(SettingsPage));
      expect(page.left, 0);
      expect(page.width, closeTo(_size.width, 0.5));
    });

    testWidgets('减少动效时固定底栏胶囊直接落位', (tester) async {
      await _pumpApp(
        tester,
        seed: {'reduce_motion': true, 'dock_layout': DockLayout.fixed.index},
      );
      final dock = tester.getRect(find.byType(NavigationDock));
      const pillKey = ValueKey('dock-fixed-pill');
      final before = tester.getRect(find.byKey(pillKey));
      final cell = before.width + 10;

      await tester.tapAt(Offset(dock.width * 0.625, dock.top + 30));
      await tester.pump();

      final after = tester.getRect(find.byKey(pillKey));
      expect(after.left, closeTo(before.left + cell * 2, 2));
    });
  });

  group('界面圆角', () {
    test('默认 100%，拉到 0 为直角并落盘', () async {
      final settings = await _settings();
      expect(settings.cornerScale, 1.0);

      await settings.setCornerScale(0);
      expect(settings.cornerScale, 0);
      expect(
        (await SharedPreferences.getInstance()).getDouble('corner_scale'),
        0,
      );

      final reloaded = FrostedSettings(await SharedPreferences.getInstance());
      expect(reloaded.cornerScale, 0);

      await settings.setCornerScale(9);
      expect(settings.cornerScale, AppCorners.maxScale);
    });

    testWidgets('拖动界面圆角滑杆会改比例并落盘', (tester) async {
      tester.view.physicalSize = _size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final settings = await _settings();
      await tester.pumpWidget(await _settingsHost(settings));
      await tester.pumpAndSettle();
      await tester.tap(find.text('主题与外观'));
      await tester.pumpAndSettle();

      final slider = find.byType(Slider);
      await tester.scrollUntilVisible(
        slider,
        240,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      expect(settings.cornerScale, 1.0);

      // 点轨道左端：立即视为拖到 0，而不是等一次横向拖动。
      final rect = tester.getRect(slider);
      await tester.tapAt(Offset(rect.left + 6, rect.center.dy));
      await tester.pumpAndSettle();
      expect(settings.cornerScale, 0);
      expect(
        (await SharedPreferences.getInstance()).getDouble('corner_scale'),
        0,
      );
    });

    testWidgets('圆角 0 时卡片四角变成直角', (tester) async {
      tester.view.physicalSize = _size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final settings = await _settings();
      await tester.pumpWidget(
        AppCorners(scale: 0, child: await _settingsHost(settings)),
      );
      await tester.pumpAndSettle();

      final card = find.byType(FrostedCard).first;
      final container = tester.widget<Container>(
        find.descendant(of: card, matching: find.byType(Container)).first,
      );
      final shape = (container.decoration as ShapeDecoration).shape;
      expect(shape, isA<RoundedSuperellipseBorder>());
      expect(
        (shape as RoundedSuperellipseBorder).borderRadius,
        BorderRadius.zero,
      );
    });

    testWidgets('主壳把 corner_scale 传给已打开的设置页', (tester) async {
      await _pumpApp(tester, seed: {'corner_scale': 0.0});
      await tester.tap(find.byTooltip('设置'));
      await tester.pumpAndSettle();

      final card = find.byType(FrostedCard).first;
      final container = tester.widget<Container>(
        find.descendant(of: card, matching: find.byType(Container)).first,
      );
      final shape = (container.decoration as ShapeDecoration).shape;
      expect(
        (shape as RoundedSuperellipseBorder).borderRadius,
        BorderRadius.zero,
      );
    });

    testWidgets('圆角 0 时固定底栏上沿也是直角', (tester) async {
      await _pumpApp(
        tester,
        seed: {'corner_scale': 0.0, 'dock_layout': DockLayout.fixed.index},
      );
      final glass = tester.widget<LiquidGlass>(
        find.descendant(
          of: find.byType(NavigationDock),
          matching: find.byType(LiquidGlass),
        ),
      );
      expect(glass.borderRadius?.topLeft.x, 0);
      expect(glass.borderRadius?.topRight.x, 0);
    });
  });

  group('设置入口', () {
    testWidgets('「底栏样式」开关与预览页都能切换样式', (tester) async {
      tester.view.physicalSize = _size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final settings = await _settings();
      await tester.pumpWidget(await _settingsHost(settings));
      await tester.pumpAndSettle();

      await tester.tap(find.text('布局与导航'));
      await tester.pumpAndSettle();
      expect(find.text('底栏样式'), findsOneWidget);
      expect(find.text('悬浮式 · 胶囊浮在内容上，四周留白'), findsOneWidget);

      // 行尾开关：悬浮式 -> 固定式。
      final row = find.ancestor(
        of: find.text('底栏样式'),
        matching: find.byType(FrostedListRow),
      );
      await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      expect(settings.dockLayout, DockLayout.fixed);
      expect(find.text('固定式 · 通栏贴底，选中格戴强调色'), findsOneWidget);

      // 点整行进预览页，预览用的就是真实底栏。
      await tester.tap(find.text('底栏样式'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsDockStylePage), findsOneWidget);
      expect(
        tester.widget<NavigationDock>(find.byType(NavigationDock)).style,
        NavigationDockStyle.fixed,
      );

      await tester.tap(find.text('悬浮式'));
      await tester.pumpAndSettle();
      expect(settings.dockLayout, DockLayout.floating);
      expect(
        tester.widget<NavigationDock>(find.byType(NavigationDock)).style,
        NavigationDockStyle.floating,
      );
      expect(
        (await SharedPreferences.getInstance()).getInt('dock_layout'),
        DockLayout.floating.index,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
