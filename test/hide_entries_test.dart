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
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/data/updater.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/pages/feed_page.dart';
import 'package:tieba_frosted/ui/pages/home_page.dart';
import 'package:tieba_frosted/ui/pages/reply_page.dart';
import 'package:tieba_frosted/ui/pages/settings_custom_page.dart';
import 'package:tieba_frosted/ui/routes.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/reply_sheet.dart';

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
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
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

Future<Widget> _buildCustomPageHost(FrostedSettings settings) async {
  return MultiProvider(
    providers: [ChangeNotifierProvider<FrostedSettings>.value(value: settings)],
    child: _prism(settings, const SettingsCustomPage()),
  );
}

/// 底栏上真正画出来的标签，按屏幕从左到右排好序。
List<String> _dockLabels(WidgetTester tester) {
  const labels = ['首页', '动态', '消息', '我的'];
  final found = [
    for (final label in labels)
      if (_dockText(label).evaluate().isNotEmpty)
        (label, tester.getCenter(_dockText(label)).dx),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final f in found) f.$1];
}

Finder _dockText(String label) => find.descendant(
  of: find.byType(NavigationDock),
  matching: find.text(label),
);

Widget _unwrapTab(Widget child) => child is TickerMode ? child.child : child;

IndexedStack _shellStack(WidgetTester tester) => tester
    .widgetList<IndexedStack>(find.byType(IndexedStack))
    .firstWhere((s) => s.children.any((c) => _unwrapTab(c) is HomePage));

void main() {
  group('FrostedSettings 入口开关', () {
    test('隐藏动态入口只影响可见格子，完整顺序照旧保存', () async {
      final settings = await _settings();
      expect(settings.visibleDockTabs, defaultDockTabOrder);
      expect(settings.hasFeedEntry, isTrue);

      await settings.setDockTabs(const [
        DockTab.me,
        DockTab.feed,
        DockTab.home,
        DockTab.notifications,
      ]);
      await settings.setHideFeedEntry(true);

      expect(settings.dockTabs, [
        DockTab.me,
        DockTab.feed,
        DockTab.home,
        DockTab.notifications,
      ]);
      expect(settings.visibleDockTabs, [
        DockTab.me,
        DockTab.home,
        DockTab.notifications,
      ]);
      expect(settings.hasFeedEntry, isFalse);

      final reloaded = FrostedSettings(await SharedPreferences.getInstance());
      expect(reloaded.hideFeedEntry, isTrue);
      expect(reloaded.visibleDockTabs, settings.visibleDockTabs);
    });

    test('隐藏回帖功能落盘', () async {
      final settings = await _settings();
      expect(settings.hideReplyComposer, isFalse);

      await settings.setHideReplyComposer(true);
      expect(
        (await SharedPreferences.getInstance()).getBool('hide_reply_composer'),
        isTrue,
      );

      final reloaded = FrostedSettings(await SharedPreferences.getInstance());
      expect(reloaded.hideReplyComposer, isTrue);
    });
  });

  testWidgets('自定义显示页给出两个入口开关并即时落盘', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final settings = await _settings();
    await tester.pumpWidget(await _buildCustomPageHost(settings));
    await tester.pumpAndSettle();

    expect(find.text('入口精简'), findsOneWidget);
    expect(find.text('隐藏动态页入口'), findsOneWidget);
    expect(find.text('隐藏回帖功能'), findsOneWidget);

    await tester.tap(find.text('隐藏动态页入口'));
    await tester.pumpAndSettle();
    expect(settings.hideFeedEntry, isTrue);
    expect(
      (await SharedPreferences.getInstance()).getBool('hide_feed_entry'),
      isTrue,
    );

    await tester.tap(find.text('隐藏回帖功能'));
    await tester.pumpAndSettle();
    expect(settings.hideReplyComposer, isTrue);
    expect(
      (await SharedPreferences.getInstance()).getBool('hide_reply_composer'),
      isTrue,
    );
  });

  testWidgets('隐藏动态入口后底栏只剩三格，动态页不再构建', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final settings = await _settings();
    await tester.pumpWidget(await _buildApp(settings, LocalDb.inMemory()));
    await tester.pumpAndSettle();

    expect(_dockLabels(tester), ['首页', '动态', '消息', '我的']);

    // 先停到「动态」，再把入口收起：当前页要落回第一格而不是空白。
    await tester.tap(_dockText('动态'));
    await tester.pumpAndSettle();
    expect(find.byType(FeedPage), findsOneWidget);

    await settings.setHideFeedEntry(true);
    await tester.pumpAndSettle();

    expect(_dockLabels(tester), ['首页', '消息', '我的']);
    expect(find.byType(FeedPage), findsNothing);
    final stack = _shellStack(tester);
    expect(stack.children.length, 3);
    expect(stack.index, 0);
    expect(_unwrapTab(stack.children.first), isA<HomePage>());

    // 关掉开关，格子按原顺序回来。
    await settings.setHideFeedEntry(false);
    await tester.pumpAndSettle();
    expect(_dockLabels(tester), ['首页', '动态', '消息', '我的']);
  });

  testWidgets('隐藏回帖功能时 openReply 直接收手，不进编辑页', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final settings = await _settings({'hide_reply_composer': true});
    await tester.pumpWidget(await _buildApp(settings, LocalDb.inMemory()));
    await tester.pumpAndSettle();

    final navContext = tester.element(find.text('首页'));
    final result = await openReply(
      navContext,
      forumId: 1,
      forumName: '测试',
      threadId: 1,
    );
    await tester.pumpAndSettle();

    expect(result, isNull);
    expect(find.byType(ReplyPage), findsNothing);
    expect(find.byType(ReplySheet), findsNothing);
    expect(find.text('回帖入口已隐藏，可在「设置 → 浏览与显示 → 隐藏回帖功能」重新开启'), findsOneWidget);
  });
}
