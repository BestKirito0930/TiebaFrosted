import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/core/device.dart';
import 'package:tieba_frosted/data/api.dart';
import 'package:tieba_frosted/data/cookie_vault.dart';
import 'package:tieba_frosted/data/feed_merge.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/data/tab_cache.dart';
import 'package:tieba_frosted/ui/chrome.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/pages/feed_page.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/thread_card.dart';

List<TiebaThread> _threads(List<int> ids) => [
  for (final id in ids)
    TiebaThread(id: id, threadId: id, title: '帖子$id', forumName: '显卡'),
];

class _RefreshRepo extends TiebaRepo {
  _RefreshRepo({
    required super.api,
    required super.store,
    required super.settings,
    required super.db,
    required super.mediaSaver,
    required this.pages,
  });

  final List<List<TiebaThread>> pages;
  int recCalls = 0;

  @override
  Future<List<TiebaThread>> getPersonalized({
    int loadType = 1,
    int page = 1,
  }) async {
    final index = recCalls < pages.length ? recCalls : pages.length - 1;
    recCalls++;
    return pages[index];
  }
}

Future<({FrostedSettings settings, FrostedStore store, _RefreshRepo repo})>
_makeEnv(List<List<TiebaThread>> pages) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = FrostedSettings(prefs);
  final db = LocalDb.inMemory();
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
  await store.init();
  final api = TiebaApi(
    device: TiebaDevice.ephemeral(),
    credentialProvider: () =>
        (bduss: '', stoken: '', tbs: '', uid: '', zid: '', webCookie: ''),
  );
  final repo = _RefreshRepo(
    api: api,
    store: store,
    settings: settings,
    db: db,
    mediaSaver: MediaSaver(Dio()),
    pages: pages,
  );
  return (settings: settings, store: store, repo: repo);
}

Widget _wrapPage({
  required FrostedSettings settings,
  required FrostedStore store,
  required TiebaRepo repo,
  required ChromeController chrome,
  required Widget child,
}) => MultiProvider(
  providers: [
    ChangeNotifierProvider<FrostedSettings>.value(value: settings),
    ChangeNotifierProvider<FrostedStore>.value(value: store),
    ChangeNotifierProvider<ChromeController>.value(value: chrome),
    Provider<TiebaRepo>.value(value: repo),
  ],
  child: PrismApp(
    theme: frostedTheme(
      brightness: Brightness.light,
      accentArgb: defaultAccent.toARGB32(),
    ),
    localizationsDelegates: FrostedUiLocalizations.delegates,
    supportedLocales: const [Locale('zh', 'CN')],
    locale: const Locale('zh', 'CN'),
    builder: (context, inner) => ViewScope(
      size: const Size(400, 900),
      isMobile: true,
      child: BottomInsetScope(
        inset: 0,
        child: inner ?? const SizedBox.shrink(),
      ),
    ),
    home: child,
  ),
);

void main() {
  group('mergeRefreshedFeed', () {
    test('新帖排在旧帖上方，分隔线钉在刷新前第一条旧帖', () {
      final previous = _threads([1, 2]);
      final result = mergeRefreshedFeed(
        previous: previous,
        fetched: _threads([3, 4]),
      );

      expect(result.threads.map((t) => t.effectiveId), [3, 4, 1, 2]);
      expect(result.markerId, '1');
    });

    test('抓回来的旧帖与抓取内部重复都不重复进列表', () {
      final previous = _threads([1, 2]);
      final result = mergeRefreshedFeed(
        previous: previous,
        fetched: _threads([3, 1, 4, 3]),
      );

      expect(result.threads.map((t) => t.effectiveId), [3, 4, 1, 2]);
      expect(result.markerId, '1');
    });

    test('按 effectiveId 去重，threadId 相同也算同一条', () {
      final previous = [const TiebaThread(id: 1, threadId: 10, title: '旧帖')];
      final result = mergeRefreshedFeed(
        previous: previous,
        fetched: const [TiebaThread(id: 2, threadId: 10, title: '换了个 id')],
      );

      expect(result.threads, same(previous));
      expect(result.markerId, isNull);
    });

    test('没有新帖时保留旧列表并清掉分隔线', () {
      final previous = _threads([1, 2]);
      final result = mergeRefreshedFeed(
        previous: previous,
        fetched: _threads([2, 1]),
      );

      expect(result.threads, same(previous));
      expect(result.markerId, isNull);
    });

    test('首次加载没有旧帖时直接用抓取结果', () {
      final result = mergeRefreshedFeed(
        previous: const [],
        fetched: _threads([3, 4]),
      );

      expect(result.threads.map((t) => t.effectiveId), [3, 4]);
      expect(result.markerId, isNull);
    });
  });

  group('FeedPage 刷新保留旧帖', () {
    setUp(() {
      TabSnapshotCache.instance.configureForTesting(() async => null);
    });

    tearDown(() {
      TabSnapshotCache.instance.configureForTesting(null);
    });

    testWidgets('刷新后新帖在上、旧帖仍在下方，并显示「上次刷到这里」', (tester) async {
      final env = await _makeEnv([
        _threads([1, 2]),
        _threads([3, 1, 4]),
        _threads([3, 4, 1, 2]),
      ]);
      final chrome = ChromeController();
      addTearDown(chrome.dispose);

      await tester.binding.setSurfaceSize(const Size(400, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapPage(
          settings: env.settings,
          store: env.store,
          repo: env.repo,
          chrome: chrome,
          child: const FeedPage(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widgetList<ThreadCard>(find.byType(ThreadCard))
            .map((c) => c.thread.title),
        ['帖子1', '帖子2'],
      );

      chrome.requestFeedRefresh();
      await tester.pumpAndSettle();

      expect(env.repo.recCalls, 2);
      expect(
        tester
            .widgetList<ThreadCard>(find.byType(ThreadCard))
            .map((c) => c.thread.title),
        ['帖子3', '帖子4', '帖子1', '帖子2'],
      );
      expect(find.text('上次刷到这里'), findsOneWidget);
      final dividerY = tester.getTopLeft(find.text('上次刷到这里')).dy;
      expect(dividerY, greaterThan(tester.getTopLeft(find.text('帖子4')).dy));
      expect(dividerY, lessThan(tester.getTopLeft(find.text('帖子1')).dy));

      // 再刷新一次但没抓到新帖：旧帖都还在，分隔线收起。
      chrome.requestFeedRefresh();
      await tester.pumpAndSettle();

      expect(env.repo.recCalls, 3);
      expect(find.text('上次刷到这里'), findsNothing);
      expect(
        tester
            .widgetList<ThreadCard>(find.byType(ThreadCard))
            .map((c) => c.thread.title),
        ['帖子3', '帖子4', '帖子1', '帖子2'],
      );
    });
  });
}
