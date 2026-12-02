import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/core/device.dart';
import 'package:tieba_frosted/core/html_text.dart';
import 'package:tieba_frosted/data/api.dart';
import 'package:tieba_frosted/data/cookie_vault.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/ui/pages/thread_page.dart';
import 'package:tieba_frosted/ui/theme.dart';

class _FakeThreadRepo extends TiebaRepo {
  _FakeThreadRepo({
    required super.api,
    required super.store,
    required super.settings,
    required super.db,
    required super.mediaSaver,
  });

  final List<int> requestedSortTypes = [];

  @override
  Future<ThreadPageResult> getThreadPage({
    required int threadId,
    int page = 1,
    int postId = 0,
    bool seeLz = false,
    int sortType = 0,
    bool back = false,
    int forumId = 0,
    int lastPid = 0,
    bool mark = false,
    int jumpFloorNum = 0,
  }) async {
    requestedSortTypes.add(sortType);
    final longBody = List.generate(
      45,
      (i) => '主楼长文第 ${i + 1} 行，用于把评论区推到首屏以下。',
    ).join('\n');
    final firstFloor = TiebaPost(
      id: 1,
      floor: 1,
      time: 1764000000,
      authorId: 100,
      author: const TiebaUser(id: 100, name: 'lz', nameShow: '楼主'),
      content: [RichTextNode(longBody)],
    );
    final label = switch (sortType) {
      1 => '倒序回复',
      2 => '热门回复',
      _ => '正序回复',
    };
    final replies = [
      for (var i = 0; i < 16; i++)
        TiebaPost(
          id: sortType * 1000 + i + 2,
          floor: i + 2,
          time: 1764000000 + i * 60,
          authorId: 200 + i,
          author: TiebaUser(id: 200 + i, name: 'u$i', nameShow: '吧友$i'),
          content: [RichTextNode('$label #${i + 1}')],
        ),
    ];
    return ThreadPageResult(
      thread: const TiebaThread(
        id: 888,
        threadId: 888,
        title: '测试帖子标题',
        forumId: 1,
        forumName: '测试',
        replyNum: 16,
      ),
      forum: const TiebaForum(id: 1, name: '测试'),
      page: const TiebaPageInfo(currentPage: 1, totalPage: 1, hasMore: false),
      firstFloorPost: firstFloor,
      posts: [firstFloor, ...replies],
      sortType: sortType,
    );
  }
}

void main() {
  testWidgets('评论区切换排序时直接定位到评论顶部而非帖子顶部', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = FrostedSettings(prefs);
    final db = LocalDb.inMemory();
    final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
    await store.init();
    final api = TiebaApi(
      device: TiebaDevice.ephemeral(),
      credentialProvider: () => (
        bduss: '',
        stoken: '',
        tbs: '',
        uid: '',
        zid: '',
        webCookie: '',
      ),
    );
    final repo = _FakeThreadRepo(
      api: api,
      store: store,
      settings: settings,
      db: db,
      mediaSaver: MediaSaver(Dio()),
    );

    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<FrostedSettings>.value(value: settings),
          ChangeNotifierProvider<FrostedStore>.value(value: store),
          Provider<TiebaRepo>.value(value: repo),
        ],
        child: PrismApp(
          theme: frostedTheme(
            brightness: Brightness.light,
            accentArgb: defaultAccent.toARGB32(),
          ),
          builder: (context, child) => ViewScope(
            size: const Size(400, 800),
            isMobile: true,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const ThreadPage(threadId: 888, forumName: '测试'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 先滚到让「倒序」排序胶囊出现在屏内中部，但不在页面最顶部。
    final scrollView = find.byType(CustomScrollView);
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: scrollView, matching: find.byType(Scrollable)),
    );
    await tester.dragUntilVisible(
      find.text('倒序'),
      scrollView,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, greaterThan(200));

    // 切换为「倒序」排序。
    await tester.tap(find.text('倒序'));
    await tester.pumpAndSettle();

    expect(repo.requestedSortTypes, [0, 1]);
    expect(find.text('倒序回复 #1'), findsOneWidget);
    // 绝不能跳回帖子顶部（offset == 0），应停在评论区顶部附近。
    expect(
      scrollable.position.pixels,
      greaterThan(300),
      reason: '切换排序后不应回到主楼顶部',
    );
    final sortBarTop = tester.getTopLeft(find.text('倒序')).dy;
    expect(
      sortBarTop,
      inInclusiveRange(40.0, 160.0),
      reason: '排序栏应紧贴顶栏下方（评论区顶部）',
    );

    // 继续切换为「热门」，同样停在评论区顶部。
    await tester.tap(find.text('热门'));
    await tester.pumpAndSettle();
    expect(repo.requestedSortTypes, [0, 1, 2]);
    expect(find.text('热门回复 #1'), findsOneWidget);
    expect(scrollable.position.pixels, greaterThan(300));
    expect(tester.getTopLeft(find.text('热门')).dy, inInclusiveRange(40.0, 160.0));
  });
}
