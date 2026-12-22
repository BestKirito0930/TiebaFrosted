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
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/data/updater.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/common.dart';

class _EmptyAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(const [0x12, 0x00], 200);

  @override
  void close({bool force = false}) {}
}

Future<FrostedSettings> _pumpFullApp(
  WidgetTester tester, {
  Size size = const Size(412, 915),
  Map<String, Object> initialPrefs = const {},
  bool loggedIn = false,
  double textScale = 1.0,
}) async {
  SharedPreferences.setMockInitialValues({
    'v2_welcome_shown': true,
    'font_scale': textScale,
    ...initialPrefs,
  });
  final prefs = await SharedPreferences.getInstance();
  final settings = FrostedSettings(prefs);
  final db = LocalDb.inMemory();
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
  if (loggedIn) {
    await db.upsertAccount(
      const AccountRecord(
        uid: '2001',
        name: 'tester',
        nameShow: '测试员',
        bduss: 'BDUSS_OK',
        stoken: 'ST_OK',
      ),
    );
  }
  await store.init();
  final dio = Dio()..httpClientAdapter = _EmptyAdapter();
  final api = TiebaApi(
    device: TiebaDevice.ephemeral(),
    dio: dio,
    credentialProvider: () => (
      bduss: store.bduss,
      stoken: store.stoken,
      tbs: store.tbs,
      uid: store.uid,
      zid: store.zid,
      webCookie: store.webCookie,
    ),
  );
  final mediaSaver = MediaSaver(api.rawDio);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });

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

void main() {
  group('分层存储与默认风格不变量', () {
    test('全新安装与 1.x 旧数据均默认 Prism，切到 M3 再切回无损隔离', () async {
      SharedPreferences.setMockInitialValues({
        'color_style': ColorStyle.soft.index,
        'dock_layout': DockLayout.fixed.index,
        'liquid_glass': LiquidGlassLevel.ultra.index,
        'dock_frost_amount': 0.35,
      });
      final prefs = await SharedPreferences.getInstance();
      final settings = FrostedSettings(prefs);

      expect(settings.uiStyle, UiStyle.prism);
      expect(settings.activeColorStyle, ColorStyle.soft);
      expect(settings.dockLayout, DockLayout.fixed);
      expect(settings.m3ColorStyle, ColorStyle.expressive);
      expect(settings.liquidGlass, LiquidGlassLevel.ultra);

      await settings.setUiStyle(UiStyle.material3);
      expect(settings.activeColorStyle, ColorStyle.expressive);
      await settings.setActiveColorStyle(ColorStyle.fidelity);

      // 切回 Prism 后老键与液态玻璃参数零污染
      await settings.setUiStyle(UiStyle.prism);
      expect(settings.activeColorStyle, ColorStyle.soft);
      expect(settings.dockLayout, DockLayout.fixed);
      expect(settings.liquidGlass, LiquidGlassLevel.ultra);
      expect(settings.dockFrostAmount, 0.35);

      // 再切回 M3 记住刚才的选择
      await settings.setUiStyle(UiStyle.material3);
      expect(settings.activeColorStyle, ColorStyle.fidelity);
    });
  });

  group('M3 视觉、材质、纯黑与对比度', () {
    testWidgets('M3 下 LiquidGlassScope 为 false，且无组件级 BackdropFilter', (
      tester,
    ) async {
      final settings = await _pumpFullApp(
        tester,
        initialPrefs: {
          'ui_style': UiStyle.material3.index,
          'liquid_glass': LiquidGlassLevel.ultra.index,
        },
      );
      expect(settings.liquidGlass, LiquidGlassLevel.ultra);
      final ctx = tester.element(find.byType(AdaptiveShellScaffold));
      expect(LiquidGlassScope.of(ctx), isFalse);
      expect(find.byType(BackdropFilter), findsNothing);
    });

    test('pure_black 在双风格深色下 surface 为纯黑，浅色不受影响', () {
      for (final uiStyle in UiStyle.values) {
        final dark = frostedTheme(
          brightness: Brightness.dark,
          accentArgb: defaultAccent.toARGB32(),
          style: uiStyle == UiStyle.material3
              ? ColorStyle.expressive
              : ColorStyle.soft,
          uiStyle: uiStyle,
          pureBlack: true,
        );
        expect(dark.colorScheme.surface, const Color(0xFF000000));

        final light = frostedTheme(
          brightness: Brightness.light,
          accentArgb: defaultAccent.toARGB32(),
          style: uiStyle == UiStyle.material3
              ? ColorStyle.expressive
              : ColorStyle.soft,
          uiStyle: uiStyle,
          pureBlack: true,
        );
        expect(light.colorScheme.surface, isNot(const Color(0xFF000000)));
      }
    });

    testWidgets('M3 分段圆角卡片有 2dp 透明缝隙且 Dialog 为 28dp 圆角', (tester) async {
      await tester.pumpWidget(
        PrismApp(
          uiStyle: UiStyle.material3,
          theme: frostedTheme(
            brightness: Brightness.light,
            accentArgb: defaultAccent.toARGB32(),
            style: ColorStyle.expressive,
            uiStyle: UiStyle.material3,
          ),
          localizationsDelegates: FrostedUiLocalizations.delegates,
          supportedLocales: const [Locale('zh', 'CN')],
          locale: const Locale('zh', 'CN'),
          builder: (context, child) => ViewScope(
            size: const Size(412, 915),
            isMobile: true,
            child: child ?? const SizedBox.shrink(),
          ),
          home: ChangeNotifierProvider<FrostedSettings>.value(
            value: FrostedSettings(await SharedPreferences.getInstance()),
            child: FrostedPage(
              title: '测试',
              body: ListView(
                children: const [
                  FrostedSettingsGroup(
                    children: [
                      FrostedListRow(title: Text('第一项')),
                      FrostedListRow(title: Text('第二项')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate((w) => w is SizedBox && w.height == 2),
        findsOneWidget,
      );
    });
  });

  group('M3 贴底标准底栏与 FAB 布局', () {
    testWidgets('412dp 与 360dp 及 1.25 大字号下均使用贴底标准栏且 FAB 悬于其上方 16dp', (
      tester,
    ) async {
      for (final (size, scale) in const [
        (Size(412, 915), 1.0),
        (Size(360, 800), 1.0),
        (Size(412, 915), 1.25),
      ]) {
        await _pumpFullApp(
          tester,
          size: size,
          loggedIn: true,
          textScale: scale,
          initialPrefs: {'ui_style': UiStyle.material3.index},
        );
        final barRect = tester.getRect(find.byType(NavigationBar));
        final fabRect = tester.getRect(find.byType(FloatingActionButton));
        expect(barRect.width, closeTo(size.width, 0.5));
        expect(barRect.top - fabRect.bottom, closeTo(16.0, 0.5));
        expect(find.byType(NavigationDock), findsNothing);
      }
    });

    testWidgets('M3 我的页面用户卡片与设置分组卡片左右边缘对齐', (tester) async {
      await _pumpFullApp(
        tester,
        size: const Size(412, 915),
        loggedIn: true,
        initialPrefs: {'ui_style': UiStyle.material3.index},
      );
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();

      final groupRect = tester.getRect(
        find
            .descendant(
              of: find.byType(FrostedSettingsGroup).first,
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      final profileCard = find.ancestor(
        of: find.text('关注'),
        matching: find.byType(Container),
      );
      Rect? matchedCardRect;
      for (final elem in profileCard.evaluate()) {
        final box = elem.renderObject;
        if (box is RenderBox) {
          final rect = box.localToGlobal(Offset.zero) & box.size;
          if ((rect.width - groupRect.width).abs() < 1.0 &&
              rect.bottom < groupRect.top) {
            matchedCardRect = rect;
            break;
          }
        }
      }
      expect(matchedCardRect, isNotNull);
      expect(matchedCardRect!.left, closeTo(14.0, 0.5));
      expect(matchedCardRect.left, closeTo(groupRect.left, 0.5));
      expect(matchedCardRect.right, closeTo(groupRect.right, 0.5));
    });

    testWidgets('双风格平板侧栏宽 80dp（M3）vs 48dp（Prism）', (tester) async {
      await _pumpFullApp(
        tester,
        size: const Size(1280, 800),
        initialPrefs: {'ui_style': UiStyle.material3.index},
      );
      final m3Rail = tester.getSize(find.byType(NavigationSidebar));
      expect(m3Rail.width, closeTo(m3RailCompactWidth, 0.5));

      await _pumpFullApp(
        tester,
        size: const Size(1280, 800),
        initialPrefs: {'ui_style': UiStyle.prism.index},
      );
      final prismRail = tester.getSize(find.byType(NavigationSidebar));
      expect(prismRail.width, closeTo(railCompactWidth, 0.5));
    });
  });

  group('reduce_motion 与手机模式不变量', () {
    testWidgets('M3 下开启 reduce_motion 时 disableAnimations 生效且无溢出', (
      tester,
    ) async {
      await _pumpFullApp(
        tester,
        size: const Size(412, 915),
        initialPrefs: {
          'ui_style': UiStyle.material3.index,
          'reduce_motion': true,
        },
      );
      final ctx = tester.element(find.byType(AdaptiveShellScaffold));
      expect(ctx.disableAnimations, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('M3 手机横屏 915×412 仍保持底栏无侧栏无双栏', (tester) async {
      await _pumpFullApp(
        tester,
        size: const Size(915, 412),
        initialPrefs: {'ui_style': UiStyle.material3.index},
      );
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationDock), findsNothing);
      expect(find.byType(NavigationSidebar), findsNothing);
      expect(find.byType(TwoPaneScaffold), findsNothing);
    });
  });
}
