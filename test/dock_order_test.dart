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
import 'package:tieba_frosted/data/dock_tabs.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/notice_center.dart';
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/data/updater.dart';
import 'package:tieba_frosted/ui/chrome.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/pages/feed_page.dart';
import 'package:tieba_frosted/ui/pages/me_page.dart';
import 'package:tieba_frosted/ui/pages/settings_dock_page.dart';
import 'package:tieba_frosted/ui/pages/settings_page.dart';
import 'package:tieba_frosted/ui/theme.dart';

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

Future<TiebaFrostedApp> _buildApp(FrostedSettings settings, LocalDb db) async {
  final prefs = await SharedPreferences.getInstance();
  final cookies = CookieVault();
  final store = FrostedStore(db: db, prefs: prefs, cookies: cookies);
  await store.init();
  final dio = Dio()..httpClientAdapter = _EmptyAdapter();
  final api = TiebaApi(
    device: TiebaDevice.ephemeral(),
    dio: dio,
    credentialProvider: () => (
      bduss: store.bduss,
      stoken: store.stoken,
      tbs: store.tbs,
      uid: store.activeUid ?? '',
      zid: '',
      webCookie: '',
    ),
  );
  final repo = TiebaRepo(
    api: api,
    store: store,
    settings: settings,
    db: db,
    mediaSaver: MediaSaver(api.rawDio),
  );
  return TiebaFrostedApp(
    settings: settings,
    store: store,
    db: db,
    mediaSaver: MediaSaver(api.rawDio),
    repo: repo,
    updater: FrostedUpdater(prefs),
  );
}

Future<Widget> _buildHost(FrostedSettings settings) async {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<FrostedSettings>.value(value: settings),
      ChangeNotifierProvider<ChromeController>.value(value: ChromeController()),
      Provider<LocalDb>.value(value: LocalDb.inMemory()),
    ],
    child: _prism(settings, const SettingsDockPage()),
  );
}

Future<Widget> _buildSettingsHost(FrostedSettings settings) async {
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
    child: _prism(settings, const SettingsPage()),
  );
}

Widget _prism(FrostedSettings settings, Widget home) {
  return MediaQuery(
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
      home: home,
    ),
  );
}

/// 底栏上的四个标签按屏幕从左到右排好序。
List<String> _dockLabels(WidgetTester tester) {
  const labels = ['首页', '动态', '消息', '我的'];
  final found = [
    for (final label in labels) (label, tester.getCenter(_dockText(label)).dx),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final f in found) f.$1];
}

/// 底栏里的标签（页面正文里也可能出现同名文字）。
Finder _dockText(String label) => find.descendant(
  of: find.byType(NavigationDock),
  matching: find.text(label),
);

IndexedStack _shellStack(WidgetTester tester) => tester
    .widgetList<IndexedStack>(find.byType(IndexedStack))
    .firstWhere((s) => s.children.length == 4);

Widget _unwrapTab(Widget child) => child is TickerMode ? child.child : child;

void main() {
  group('DockTab 顺序工具', () {
    test('normalize 去重、补齐缺失并保留给定先后', () {
      expect(
        normalizeDockTabOrder(const [DockTab.me, DockTab.home, DockTab.me]),
        [DockTab.me, DockTab.home, DockTab.feed, DockTab.notifications],
      );
      expect(normalizeDockTabOrder(const []), defaultDockTabOrder);
    });

    test('moveDockTab 按下标落位，越界与原地移动保持原样', () {
      const order = defaultDockTabOrder;
      // 首页下拉到第 2 位
      expect(moveDockTab(order, 0, 1), [
        DockTab.feed,
        DockTab.home,
        DockTab.notifications,
        DockTab.me,
      ]);
      // 首页一路下拉到末位
      expect(moveDockTab(order, 0, 3), [
        DockTab.feed,
        DockTab.notifications,
        DockTab.me,
        DockTab.home,
      ]);
      // 我的上提到首位
      expect(moveDockTab(order, 3, 0), [
        DockTab.me,
        DockTab.home,
        DockTab.feed,
        DockTab.notifications,
      ]);
      expect(moveDockTab(order, 1, 1), order);
      expect(moveDockTab(order, 1, 2), [
        DockTab.home,
        DockTab.notifications,
        DockTab.feed,
        DockTab.me,
      ]);
      expect(moveDockTab(order, 9, 0), order);
    });

    test('byName 只认已知身份，未知值返回 null', () {
      expect(DockTab.byName('notifications'), DockTab.notifications);
      expect(DockTab.byName('unknown'), isNull);
      expect(DockTab.byName(null), isNull);
    });
  });

  group('FrostedSettings 底栏顺序', () {
    test('改动落盘，新的实例读回同一顺序', () async {
      final settings = await _settings();
      expect(settings.dockTabs, defaultDockTabOrder);

      await settings.setDockTabs(const [
        DockTab.me,
        DockTab.home,
        DockTab.feed,
        DockTab.notifications,
      ]);
      expect(settings.dockTabs.first, DockTab.me);

      final reloaded = FrostedSettings(await SharedPreferences.getInstance());
      expect(reloaded.dockTabs, settings.dockTabs);
    });

    test('已存顺序重复 / 缺项 / 未知项都会被修正', () async {
      final settings = await _settings({
        'dock_tabs': ['feed', 'ghost', 'feed', 'me'],
      });
      expect(settings.dockTabs, [
        DockTab.feed,
        DockTab.me,
        DockTab.home,
        DockTab.notifications,
      ]);
    });

    test('重置回到出厂顺序', () async {
      final settings = await _settings({
        'dock_tabs': ['me', 'home', 'feed', 'notifications'],
      });
      await settings.resetDockTabs();
      expect(settings.dockTabs, defaultDockTabOrder);
    });
  });

  testWidgets('排序页按当前顺序列出四格，拖动后立即落盘并可重置', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final settings = await _settings();
    await tester.pumpWidget(await _buildHost(settings));
    await tester.pumpAndSettle();

    final labels = ['首页', '动态', '消息', '我的'];
    final hints = [
      '关注的贴吧与首页推荐',
      '推荐、关注与热榜信息流',
      '回复我、赞我、@我 与私信',
      '个人主页、收藏与设置入口',
    ];
    final tops = [
      for (final hint in hints) tester.getCenter(find.text(hint)).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
    for (var i = 0; i < labels.length; i++) {
      expect(
        find.descendant(
          of: find
              .ancestor(
                of: find.text(hints[i]),
                matching: find.byType(ReorderDragStartListener),
              )
              .first,
          matching: find.text(labels[i]),
        ),
        findsOneWidget,
        reason: '第 ${i + 1} 行应当是「${labels[i]}」',
      );
    }

    // 拖动由 SliverReorderableList 回调驱动：等价于把第一行往下拖两格
    final list = tester.widget<SliverReorderableList>(
      find.byWidgetPredicate((w) => w is SliverReorderableList),
    );
    list.onReorderItem!(0, 2);
    await tester.pumpAndSettle();

    expect(settings.dockTabs, [
      DockTab.feed,
      DockTab.notifications,
      DockTab.home,
      DockTab.me,
    ]);

    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    expect(settings.dockTabs, defaultDockTabOrder);
  });

  testWidgets('长按拖动第一行向下换位', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final settings = await _settings();
    await tester.pumpWidget(await _buildHost(settings));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('关注的贴吧与首页推荐')),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 60));
    await tester.pump(const Duration(milliseconds: 60));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(settings.dockTabs.first, isNot(DockTab.home));
    expect(settings.dockTabs, contains(DockTab.home));
  });

  testWidgets('设置页入口可进入排序页', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final settings = await _settings();
    await tester.pumpWidget(await _buildSettingsHost(settings));
    await tester.pumpAndSettle();

    await tester.tap(find.text('布局与导航'));
    await tester.pumpAndSettle();
    final sortRow = find.text('底栏项目排序');
    await tester.scrollUntilVisible(
      sortRow,
      160,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(sortRow);
    await tester.pumpAndSettle();

    expect(find.byType(SettingsDockPage), findsOneWidget);
    expect(find.text('预览如上。按住任意一行拖动即可换位，松手后底栏立即按新顺序排列。'), findsOneWidget);
  });

  testWidgets('底栏按设置顺序排列页面，重排后当前页不跳格', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final settings = await _settings({
      'dock_tabs': ['me', 'notifications', 'feed', 'home'],
    });
    await tester.pumpWidget(await _buildApp(settings, LocalDb.inMemory()));
    await tester.pumpAndSettle();

    expect(_dockLabels(tester), ['我的', '消息', '动态', '首页']);
    final stack = _shellStack(tester);
    expect(stack.index, 0);
    expect(_unwrapTab(stack.children.first), isA<MePage>());

    // 「动态」现在在第 3 格；切过去后再重排，选中态必须跟着页面走
    await tester.tap(_dockText('动态'));
    await tester.pumpAndSettle();
    final feedStack = _shellStack(tester);
    expect(
      _unwrapTab(feedStack.children[feedStack.index ?? 0]),
      isA<FeedPage>(),
    );

    await settings.setDockTabs(const [
      DockTab.home,
      DockTab.feed,
      DockTab.notifications,
      DockTab.me,
    ]);
    await tester.pumpAndSettle();

    expect(_dockLabels(tester), ['首页', '动态', '消息', '我的']);
    final after = _shellStack(tester);
    expect(
      _unwrapTab(after.children[after.index ?? 0]),
      isA<FeedPage>(),
      reason: '重排只换位置，不能把当前页换成别的格子',
    );
  });
}
