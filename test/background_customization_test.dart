import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/hct/hct.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tieba_frosted/data/font_scale.dart';
import 'package:tieba_frosted/data/monet_color.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/ui/pages/background_settings_page.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/app_background.dart';

/// 最小合法 1×1 蓝色 PNG。
final _tinyPngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPj/HwADBwIAMCbHYQAAAABJRU5ErkJggg==',
);

Widget _wrap(FrostedSettings settings, Widget child) {
  return ChangeNotifierProvider<FrostedSettings>.value(
    value: settings,
    child: PrismApp(
      theme: frostedTheme(
        brightness: Brightness.light,
        accentArgb: defaultAccent.toARGB32(),
      ),
      darkTheme: frostedTheme(
        brightness: Brightness.dark,
        accentArgb: defaultAccent.toARGB32(),
      ),
      builder: (context, inner) => ViewScope(
        size: MediaQuery.sizeOf(context),
        isMobile: true,
        child: inner ?? const SizedBox.shrink(),
      ),
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Monet 取色算法', () {
    test('彩色像素返回高分彩色种子，并生成 tone 40/80 两档主色', () {
      final pixels = [
        ...List.filled(20, 0xFFE0E0E0), // 灰底
        ...List.filled(80, 0xFF2B6CF6), // 鲜明蓝
      ];
      final seed = monetSeedArgbFromPixels(pixels);
      expect(seed, isNot(0));
      final hct = Hct.fromInt(seed);
      expect(hct.chroma, greaterThan(20));

      final pair = monetSeedsFromArgb(seed);
      expect(Hct.fromInt(pair.light).tone, closeTo(40, 3));
      expect(Hct.fromInt(pair.dark).tone, closeTo(80, 3));
    });

    test('全灰图回退面积最大块，全透明图返回 0', () {
      final gray = monetSeedArgbFromPixels(List.filled(50, 0xFF888888));
      expect(gray, equals(0xFF888888));
      expect(monetSeedArgbFromPixels(List.filled(20, 0x00123456)), equals(0));
      expect(monetSeedArgbFromPixels(const []), equals(0));
    });
  });

  group('背景图主题半透明表面', () {
    test('backdrop=false 时表面完全不透明，backdrop=true 时转为半透明', () {
      final solid = frostedTheme(
        brightness: Brightness.light,
        accentArgb: defaultAccent.toARGB32(),
        backdrop: false,
      );
      final translucent = frostedTheme(
        brightness: Brightness.light,
        accentArgb: defaultAccent.toARGB32(),
        backdrop: true,
      );
      expect(solid.scaffoldBackgroundColor.a, equals(1.0));
      expect(solid.colorScheme.surfaceContainer.a, equals(1.0));
      expect(translucent.scaffoldBackgroundColor.a, lessThan(1.0));
      expect(translucent.colorScheme.surfaceContainer.a, lessThan(1.0));
      expect(translucent.colorScheme.surfaceBright.a, lessThan(1.0));
    });
  });

  group('偏好读取容错加固', () {
    test('脏类型键值与坏 JSON 不会导致启动异常，全部回退默认值', () async {
      SharedPreferences.setMockInitialValues({
        'dark_mode': 'not_an_int',
        'corner_scale': 'bad_double',
        'blur_effects': 12345,
        'accent_palette': 'not_a_list',
        'background_blur': true,
        'background_monet': 'yes',
        'font_tuning': '{"title":{"scale":"oops","weight":999}}',
        'dock_layout': 999,
      });
      final prefs = await SharedPreferences.getInstance();
      final settings = FrostedSettings(prefs);

      expect(settings.darkMode, equals(0));
      expect(settings.cornerScale, equals(1.0));
      expect(settings.blurEffects, isTrue);
      expect(settings.accentPalette, isEmpty);
      expect(settings.backgroundBlur, equals(defaultBackgroundBlur));
      expect(settings.backgroundMonet, isFalse);
      expect(settings.dockLayout, equals(DockLayout.floating));
      expect(settings.tuningOf(FontCategory.title).scale, equals(1.0));
    });

    test('换背景图自动清零旧的取色种子与失败标志', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = FrostedSettings(prefs);

      await settings.setBackgroundImage('/tmp/a.png');
      await settings.setBackgroundSeed(0xFF3366CC);
      expect(settings.backgroundSeed, equals(0xFF3366CC));

      await settings.setBackgroundImage('/tmp/b.png');
      expect(settings.backgroundImagePath, equals('/tmp/b.png'));
      expect(settings.backgroundSeed, equals(0));
      expect(settings.backgroundSeedFailed, isFalse);
    });
  });

  group('自定义背景设置页', () {
    testWidgets('有图时渲染预览、模糊滑杆生效且 Monet 开关可切换', (tester) async {
      final dir = Directory.systemTemp.createTempSync('tf_bg_test_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final imgFile = File('${dir.path}${Platform.pathSeparator}bg.png')
        ..writeAsBytesSync(_tinyPngBytes);

      SharedPreferences.setMockInitialValues({
        'background_image_path': imgFile.path,
        'background_blur': 12,
      });
      final prefs = await SharedPreferences.getInstance();
      final settings = FrostedSettings(prefs);

      await tester.pumpWidget(_wrap(settings, const BackgroundSettingsPage()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(FrostedImageBackdrop), findsOneWidget);
      expect(find.text('更换背景图'), findsOneWidget);

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('background-blur-slider')),
        160,
        scrollable: scrollable,
      );
      final slider = tester.widget<Slider>(
        find.byKey(const ValueKey('background-blur-slider')),
      );
      slider.onChanged!(24);
      await tester.pump();
      expect(settings.backgroundBlur, equals(24));
      expect(find.text('24'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('background-monet-switch')),
        160,
        scrollable: scrollable,
      );
      final monetSwitch = tester.widget<Switch>(
        find.byKey(const ValueKey('background-monet-switch')),
      );
      expect(monetSwitch.onChanged, isNotNull);
      monetSwitch.onChanged!(true);
      await tester.pump();
      expect(settings.backgroundMonet, isTrue);

      await settings.setBackgroundSeed(0xFF2B6CF6);
      await tester.pump();
      expect(find.text('浅色主色'), findsOneWidget);
      expect(find.text('深色主色'), findsOneWidget);
    });
  });
}
