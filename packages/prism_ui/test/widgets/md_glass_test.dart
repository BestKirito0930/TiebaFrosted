import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

Widget _wrapM3(
  Widget child, {
  Brightness brightness = Brightness.light,
  UiStyle uiStyle = UiStyle.material3,
  M3ContrastLevel contrast = M3ContrastLevel.standard,
  bool pureBlack = false,
  bool disableAnimations = false,
  double textScale = 1.0,
  Size size = const Size(412, 915),
}) {
  final scheme = seededColorScheme(
    seedColor: const Color(0xFF4E9EF5),
    brightness: brightness,
    style: uiStyle == UiStyle.material3
        ? ColorStyle.expressive
        : ColorStyle.soft,
    uiStyle: uiStyle,
    contrastLevel: contrast.value,
    pureBlack: pureBlack,
  );
  return MediaQuery(
    data: MediaQueryData(
      size: size,
      disableAnimations: disableAnimations,
      textScaler: TextScaler.linear(textScale),
    ),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: PrismApp(
        theme: ThemeData(colorScheme: scheme, uiStyle: uiStyle),
        darkTheme: ThemeData(
          colorScheme: seededColorScheme(
            seedColor: const Color(0xFF4E9EF5),
            brightness: Brightness.dark,
            style: uiStyle == UiStyle.material3
                ? ColorStyle.expressive
                : ColorStyle.soft,
            uiStyle: uiStyle,
            contrastLevel: contrast.value,
            pureBlack: pureBlack,
          ),
          uiStyle: uiStyle,
        ),
        themeMode: brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light,
        uiStyle: uiStyle,
        contrastLevel: contrast,
        pureBlack: pureBlack,
        textScale: textScale,
        liquidGlass: LiquidGlassQuality.standard,
        home: child,
      ),
    ),
  );
}

void main() {
  group('HCT 色阶与对比度', () {
    test('M3 解除 iOS 覆写并支持 Expressive/Fidelity/Vibrant', () {
      const seed = Color(0xFF4E9EF5);
      final light = seededColorScheme(
        seedColor: seed,
        brightness: Brightness.light,
        style: ColorStyle.expressive,
        uiStyle: UiStyle.material3,
      );
      final dark = seededColorScheme(
        seedColor: seed,
        brightness: Brightness.dark,
        style: ColorStyle.expressive,
        uiStyle: UiStyle.material3,
      );
      expect(light.surface.tone, closeTo(98, 2));
      expect(light.surfaceContainerLow.tone, closeTo(96, 2));
      expect(light.surfaceContainer.tone, closeTo(94, 2));
      expect(light.surfaceContainerHigh.tone, closeTo(92, 2));
      expect(light.surfaceContainerHighest.tone, closeTo(90, 2));
      expect(dark.surface.tone, closeTo(6, 2));
      expect(dark.surfaceContainer.tone, closeTo(12, 2));
      expect(dark.surfaceContainerHigh.tone, closeTo(17, 2));
      expect(dark.surfaceContainerHighest.tone, closeTo(22, 2));
      expect(dark.onSurface.tone, closeTo(90, 2));

      final fidelity = seededColorScheme(
        seedColor: seed,
        brightness: Brightness.light,
        style: ColorStyle.fidelity,
        uiStyle: UiStyle.material3,
      );
      expect(fidelity.primary.toARGB32(), isNot(light.primary.toARGB32()));
    });

    test('AMOLED 纯黑在 M3 深色下精准落为 0 → 4 → 6 → 11 → 16', () {
      final pure = seededColorScheme(
        seedColor: const Color(0xFF4E9EF5),
        brightness: Brightness.dark,
        style: ColorStyle.expressive,
        uiStyle: UiStyle.material3,
        pureBlack: true,
      );
      expect(pure.surface, const Color(0xFF000000));
      expect(pure.surfaceContainerLowest, const Color(0xFF000000));
      expect(pure.surfaceContainerLow.tone, closeTo(4, 1.5));
      expect(pure.surfaceContainer.tone, closeTo(6, 1.5));
      expect(pure.surfaceContainerHigh.tone, closeTo(11, 1.5));
      expect(pure.surfaceContainerHighest.tone, closeTo(16, 1.5));
    });

    test('对比度档位提高 onSurface 与 onSurfaceVariant 对比', () {
      const seed = Color(0xFF4E9EF5);
      final std = seededColorScheme(
        seedColor: seed,
        brightness: Brightness.light,
        style: ColorStyle.soft,
        uiStyle: UiStyle.material3,
        contrastLevel: 0.0,
      );
      final high = seededColorScheme(
        seedColor: seed,
        brightness: Brightness.light,
        style: ColorStyle.soft,
        uiStyle: UiStyle.material3,
        contrastLevel: 1.0,
      );
      expect(
        (high.surface.tone - high.onSurfaceVariant.tone).abs(),
        greaterThan((std.surface.tone - std.onSurfaceVariant.tone).abs()),
      );
    });
  });

  group('M3 材质、排版与组件', () {
    testWidgets('M3 下 PrismApp 自动关闭 LiquidGlassScope', (tester) async {
      bool? glassEnabled;
      await tester.pumpWidget(
        _wrapM3(
          Builder(
            builder: (context) {
              glassEnabled = LiquidGlassScope.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(glassEnabled, isFalse);
    });

    testWidgets('M3 排版标尺切换到 CJK Expressive 规格', (tester) async {
      TextStyle? bodyM3;
      TextStyle? bodyPrism;
      await tester.pumpWidget(
        _wrapM3(
          Builder(
            builder: (context) {
              bodyM3 = AppTextStyle.body.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpWidget(
        _wrapM3(
          Builder(
            builder: (context) {
              bodyPrism = AppTextStyle.body.of(context);
              return const SizedBox.shrink();
            },
          ),
          uiStyle: UiStyle.prism,
        ),
      );
      expect(bodyM3!.fontSize, 16);
      expect(bodyM3!.letterSpacing, 0.25);
      expect(bodyPrism!.fontSize, 17);
      expect(bodyPrism!.letterSpacing, 0);
    });

    testWidgets('M3 AlertDialog 为 28dp 圆角矩形', (tester) async {
      await tester.pumpWidget(
        _wrapM3(
          const AlertDialog(
            title: '提示',
            actions: [
              TextButton(onPressed: null, child: Text('取消')),
              TextButton(onPressed: null, child: Text('确定')),
            ],
            child: Text('内容'),
          ),
        ),
      );
      final shape = tester
          .widget<PhysicalShape>(find.byType(PhysicalShape).last)
          .clipper;
      expect(shape, isA<ShapeBorderClipper>());
      final border = (shape as ShapeBorderClipper).shape;
      expect(border, isA<RoundedRectangleBorder>());
      expect(
        (border as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(28),
      );
    });

    testWidgets('M3 统一贴底标准底栏 + FAB 上移避让与 80dp Rail 命中', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _wrapM3(
          AdaptiveShellScaffold(
            body: const SizedBox.expand(),
            destinations: const [
              NavigationDockDestination(glyph: Glyphs.search, label: '首页'),
              NavigationDockDestination(glyph: Glyphs.tune, label: '发现'),
              NavigationDockDestination(glyph: Glyphs.edit, label: '我的'),
            ],
            selectedIndex: 0,
            onSelected: (_) {},
            floatingActionButton: FloatingActionButton.circular(
              onPressed: () {},
              icon: const GlyphIcon(Glyphs.add),
            ),
          ),
          size: const Size(412, 915),
        ),
      );
      final barRect = tester.getRect(find.byType(NavigationBar));
      final fabRect = tester.getRect(find.byType(FloatingActionButton));
      expect(barRect.width, closeTo(412.0, 0.5));
      expect(barRect.height, closeTo(m3FixedBarHeight, 0.5));
      expect(barRect.top - fabRect.bottom, closeTo(16.0, 0.5));
      expect(find.byType(NavigationDock), findsNothing);

      // M3 Rail 命中几何
      expect(
        railIndexAt(
          const Offset(40, 80),
          count: 4,
          paneWidth: m3RailCompactWidth,
          uiStyle: UiStyle.material3,
        ),
        0,
      );
      expect(
        railIndexAt(
          const Offset(40, 140),
          count: 4,
          paneWidth: m3RailCompactWidth,
          uiStyle: UiStyle.material3,
        ),
        1,
      );
    });

    testWidgets('SharedAxisPageRoute 支持页内跟手滑动返回预览（国产 ROM 兜底）', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _wrapM3(
          Navigator(
            key: navKey,
            onGenerateRoute: (_) =>
                SharedAxisPageRoute<void>(builder: (_) => const Text('root')),
          ),
        ),
      );
      final route = SharedAxisPageRoute<void>(
        builder: (_) => const ColoredBox(
          color: Color(0xFFFFFFFF),
          child: Center(child: Text('page2')),
        ),
      );
      navKey.currentState!.push(route);
      await tester.pumpAndSettle();
      expect(route.popGestureEnabled, isTrue);

      final gesture = await tester.startGesture(const Offset(16, 400));
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await gesture.moveBy(const Offset(140, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 120));
      expect(route.isDragBackActive, isTrue);
      expect(route.animation!.value, lessThan(0.85));

      await gesture.moveBy(const Offset(160, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 120));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('page2'), findsNothing);
      expect(find.text('root'), findsOneWidget);
    });

    testWidgets('ExpressiveLoadingIndicator 与 OnboardingFlow 4 屏零溢出', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapM3(const Center(child: ExpressiveLoadingIndicator(size: 40))),
      );
      await tester.pump(const Duration(milliseconds: 200));

      for (final viewport in const [
        Size(412, 915),
        Size(915, 412),
        Size(800, 1280),
        Size(1280, 800),
      ]) {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrapM3(
            OnboardingFlow(
              appName: 'Demo',
              appIcon: const GlyphIcon(Glyphs.sparkles, size: 40),
              currentStyle: UiStyle.material3,
              onStyleChanged: (_) {},
              darkMode: 0,
              onDarkModeChanged: (_) {},
              pureBlack: false,
              onPureBlackChanged: (_) {},
              accentColor: 0,
              accentOptions: const [
                OnboardingAccentOption(
                  value: 0,
                  label: '默认',
                  color: Color(0xFF4E9EF5),
                ),
              ],
              onAccentChanged: (_) {},
              colorStyle: ColorStyle.expressive,
              colorStyleOptions: const [(ColorStyle.expressive, 'Expressive')],
              onColorStyleChanged: (_) {},
              isLoggedIn: false,
              sampleCardBuilder: (_) => const Card(child: Text('样板卡片')),
              previewDestinations: const [
                NavigationDockDestination(glyph: Glyphs.search, label: '首页'),
                NavigationDockDestination(glyph: Glyphs.edit, label: '我的'),
              ],
              highlights: const [
                OnboardingHighlight(
                  icon: Glyphs.sparkles,
                  title: '亮点 1',
                  subtitle: '说明 1',
                ),
              ],
              tips: const [
                OnboardingTipCard(
                  icon: Glyphs.tune,
                  title: '贴士 1',
                  description: '描述 1',
                ),
              ],
              onSkip: () {},
              onFinish: () {},
              onLoginFirst: () {},
            ),
            size: viewport,
            disableAnimations: true,
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    });
  });
}
