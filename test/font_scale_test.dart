import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/data/font_scale.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/ui/chrome.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/pages/settings_font_page.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/common.dart';

const _size = Size(412, 915);

Future<FrostedSettings> _settings([Map<String, Object> seed = const {}]) async {
  SharedPreferences.setMockInitialValues(seed);
  return FrostedSettings(await SharedPreferences.getInstance());
}

Future<Widget> _host(FrostedSettings settings) async => MultiProvider(
  providers: [
    ChangeNotifierProvider<FrostedSettings>.value(value: settings),
    ChangeNotifierProvider<ChromeController>.value(value: ChromeController()),
    Provider<LocalDb>.value(value: LocalDb.inMemory()),
  ],
  child: MediaQuery(
    data: const MediaQueryData(
      size: _size,
      padding: EdgeInsets.only(top: 44, bottom: 24),
      viewPadding: EdgeInsets.only(top: 44, bottom: 24),
    ),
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
        child: BottomInsetScope(
          inset: NavigationDock.insetOf(context),
          child: inner ?? const SizedBox.shrink(),
        ),
      ),
      home: const SettingsFontPage(),
    ),
  ),
);

double _titleSize(WidgetTester tester) => tester
    .widget<Text>(find.text('深思，快告诉我们答案！'))
    .style!
    .fontSize!;

void main() {
  group('FontTuning 数据层', () {
    test('步进对齐并夹住范围', () {
      expect(stepFontTuning(1.0, 1), 1.05);
      expect(stepFontTuning(1.0, -1), 0.95);
      expect(stepFontTuning(1.03, 0), 1.05);
      expect(stepFontTuning(2.0, 0), maxFontTuning);
      expect(stepFontTuning(0.1, 0), minFontTuning);
      expect(stepFontTuning(double.nan, 0), 1.0);
    });

    test('编解码往返，缺失分类补齐，未知值回退', () {
      final encoded = encodeFontTuning({
        FontCategory.title: const FontTuning(
          scale: 1.15,
          weight: FontWeightChoice.bold,
        ),
      });
      final decoded = decodeFontTuning(encoded);
      expect(decoded[FontCategory.title]!.scale, 1.15);
      expect(decoded[FontCategory.title]!.weight, FontWeightChoice.bold);
      expect(decoded[FontCategory.body]!.isNeutral, isTrue);
      expect(decoded.length, FontCategory.values.length);

      expect(decodeFontTuning('not json'), defaultFontTuning);
      expect(decodeFontTuning(null), defaultFontTuning);
      expect(
        decodeFontTuning('{"title":{"scale":9,"weight":"nope"}}')[
                FontCategory.title]!
            .scale,
        maxFontTuning,
      );
    });

    test('isDefaultFontTuning 只认全默认', () {
      expect(isDefaultFontTuning(defaultFontTuning), isTrue);
      expect(
        isDefaultFontTuning(normalizeFontTuning({
          FontCategory.reply: const FontTuning(scale: 1.1),
        })),
        isFalse,
      );
    });
  });

  group('FrostedSettings 排版微调', () {
    test('按分类调字号与字重并落盘，新实例读回', () async {
      final settings = await _settings();
      expect(settings.tuningOf(FontCategory.title).isNeutral, isTrue);

      await settings.adjustFontTuning(FontCategory.title, scaleSteps: 2);
      await settings.adjustFontTuning(
        FontCategory.reply,
        weight: FontWeightChoice.bold,
      );

      expect(settings.tuningOf(FontCategory.title).scale, 1.1);
      expect(settings.tuningOf(FontCategory.reply).weight, FontWeightChoice.bold);
      expect(settings.tuningOf(FontCategory.body).isNeutral, isTrue);

      final reloaded = FrostedSettings(await SharedPreferences.getInstance());
      expect(reloaded.tuningOf(FontCategory.title).scale, 1.1);
      expect(
        reloaded.tuningOf(FontCategory.reply).weight,
        FontWeightChoice.bold,
      );
    });

    test('全部重置回到出厂，并清掉存储', () async {
      final settings = await _settings();
      await settings.adjustFontTuning(FontCategory.subpost, scaleSteps: 3);
      await settings.resetFontTuning();

      expect(isDefaultFontTuning(settings.fontTuning), isTrue);
      expect(
        (await SharedPreferences.getInstance()).getString('font_tuning'),
        isNull,
      );
    });
  });

  testWidgets('预览面板沿用示例文本，调标题只影响标题', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final settings = await _settings();
    await tester.pumpWidget(await _host(settings));
    await tester.pumpAndSettle();

    // 用户给的示例文本全在预览里
    expect(find.text('深思，快告诉我们答案！'), findsOneWidget);
    expect(find.text('Longquawl'), findsOneWidget);
    expect(find.text('快告诉我们，生命、宇宙以及一切的伟大问题答案！'), findsOneWidget);
    expect(find.text('2楼'), findsOneWidget);
    expect(find.text('深思'), findsOneWidget);
    expect(find.text('你们不会喜欢这个答案的。'), findsOneWidget);
    expect(
      find.textContaining('我们必须知道！现在！', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('好吧，那个伟大问题的答案...42。', findRichText: true),
      findsOneWidget,
    );

    final baseTitle = _titleSize(tester);
    final bodyBefore = tester
        .widget<Text>(find.text('快告诉我们，生命、宇宙以及一切的伟大问题答案！'))
        .style!
        .fontSize!;

    // 标题 +1 档
    final titleRow = find.ancestor(
      of: find.text('帖子标题与列表标题'),
      matching: find.byType(Row),
    );
    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('标题'),
          matching: find.byType(FrostedCard),
        ),
        matching: find.text('+'),
      ),
    );
    await tester.pumpAndSettle();

    expect(settings.tuningOf(FontCategory.title).scale, 1.05);
    expect(_titleSize(tester), greaterThan(baseTitle));
    expect(
      tester
          .widget<Text>(find.text('快告诉我们，生命、宇宙以及一切的伟大问题答案！'))
          .style!
          .fontSize,
      bodyBefore,
      reason: '标题的字号不应该带动正文',
    );
    expect(titleRow, findsWidgets);
  });

  testWidgets('字重档位与全部重置', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final settings = await _settings({
      'font_tuning': '{"author":{"scale":1.2,"weight":"bold"}}',
    });
    await tester.pumpWidget(await _host(settings));
    await tester.pumpAndSettle();

    expect(settings.tuningOf(FontCategory.author).scale, 1.2);
    final authorText = tester.widget<Text>(find.text('Longquawl'));
    expect(authorText.style!.fontWeight, FontWeight.w700);

    // 「全部重置」把分类微调与全局缩放一起归零
    await settings.setFontScale(1.2);
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部重置'));
    await tester.pumpAndSettle();

    expect(isDefaultFontTuning(settings.fontTuning), isTrue);
    expect(settings.fontScale, 1.0);
    expect(
      tester.widget<Text>(find.text('Longquawl')).style!.fontWeight,
      FontWeight.w600,
      reason: '重置后回到 headline 的设计字重',
    );
  });
}
