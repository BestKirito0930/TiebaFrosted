import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/ui/chrome.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/pages/history_page.dart';
import 'package:tieba_frosted/ui/theme.dart';

const _size = Size(412, 915);
const _padding = EdgeInsets.only(top: 44, bottom: 24);

Future<Widget> _buildHost(LocalDb db) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = FrostedSettings(prefs);
  final chrome = ChromeController();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<FrostedSettings>.value(value: settings),
      ChangeNotifierProvider<ChromeController>.value(value: chrome),
      Provider<LocalDb>.value(value: db),
    ],
    child: MediaQuery(
      data: const MediaQueryData(
        size: _size,
        padding: _padding,
        viewPadding: _padding,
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
        home: const HistoryPage(),
      ),
    ),
  );
}

Future<LocalDb> _seededDb() async {
  final db = LocalDb.inMemory();
  await db.upsertHistory(
    const HistoryRecord(
      type: 1,
      itemId: '原神',
      title: '原神吧',
      subtitle: '关注 128 万',
      timestamp: 1000,
    ),
  );
  await db.upsertHistory(
    const HistoryRecord(
      type: 2,
      itemId: '102',
      title: 'Flutter 布局笔记',
      subtitle: 'Flutter吧',
      extra: 'Flutter',
      timestamp: 2000,
    ),
  );
  await db.upsertHistory(
    const HistoryRecord(
      type: 2,
      itemId: '101',
      title: '原神新版本前瞻',
      subtitle: '原神吧',
      extra: '原神',
      timestamp: 3000,
    ),
  );
  return db;
}

Finder _title(String text) => find.textContaining(text, findRichText: true);

void main() {
  group('LocalDb 浏览历史搜索', () {
    test('按标题 / 副标题 / 吧名匹配，忽略大小写，并尊重分类过滤', () async {
      final db = await _seededDb();

      expect(
        (await db.getHistory(keyword: 'flutter')).map((h) => h.itemId),
        ['102'],
      );
      expect(
        (await db.getHistory(keyword: '前瞻')).map((h) => h.itemId),
        ['101'],
      );
      expect(
        (await db.getHistory(keyword: '关注')).map((h) => h.itemId),
        ['原神'],
      );
      expect(
        (await db.getHistory(type: 2, keyword: '原神')).map((h) => h.itemId),
        ['101'],
      );
      expect(
        (await db.getHistory(type: 1, keyword: '原神')).map((h) => h.itemId),
        ['原神'],
      );
      expect(await db.getHistory(keyword: '   '), hasLength(3));
      expect(await db.getHistory(keyword: '没有这条记录'), isEmpty);
    });
  });

  testWidgets('搜索按钮展开输入框，按关键词过滤并在取消后恢复', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(await _buildHost(await _seededDb()));
    await tester.pumpAndSettle();

    expect(_title('原神新版本前瞻'), findsOneWidget);
    expect(_title('Flutter 布局笔记'), findsOneWidget);

    await tester.tap(find.byTooltip('搜索'));
    await tester.pumpAndSettle();
    expect(find.byType(SearchField), findsOneWidget);

    await tester.enterText(find.byType(EditableText), '原神');
    await tester.pumpAndSettle();

    expect(_title('原神新版本前瞻'), findsOneWidget);
    expect(_title('Flutter 布局笔记'), findsNothing);
    expect(_title('找到 1 条匹配记录'), findsOneWidget);

    await tester.enterText(find.byType(EditableText), '没有这条记录');
    await tester.pumpAndSettle();
    expect(_title('没有匹配的历史记录'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(SearchField), findsNothing);
    expect(_title('原神新版本前瞻'), findsOneWidget);
    expect(_title('Flutter 布局笔记'), findsOneWidget);
  });

  testWidgets('搜索只在当前分类内生效，切换分类会用同一关键词重查', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(await _buildHost(await _seededDb()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('搜索'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), '原神');
    await tester.pumpAndSettle();
    expect(_title('关注 128 万'), findsNothing);
    expect(_title('原神新版本前瞻'), findsOneWidget);

    await tester.tap(find.text('贴吧'));
    await tester.pumpAndSettle();
    expect(_title('关注 128 万'), findsOneWidget);
    expect(_title('原神新版本前瞻'), findsNothing);
  });
}
