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
import 'package:tieba_frosted/data/font_scale.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/ui/pages/thread_page.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/common.dart';
import 'package:tieba_frosted/ui/widgets/post_tile.dart';
import 'package:tieba_frosted/ui/widgets/rich_text.dart';
import 'package:tieba_frosted/ui/widgets/subpost_tile.dart';

const _post = TiebaPost(
  id: 42,
  floor: 4,
  time: 1764000000,
  authorId: 7,
  author: TiebaUser(
    id: 7,
    name: 'alice',
    nameShow: '爱丽丝',
    ipAddress: '陕西',
    levelId: 12,
  ),
  content: [RichTextNode('评论区正文')],
  subPostNumber: 4,
  agree: TiebaAgree(agreeNum: 2),
);

const _firstFloorPost = TiebaPost(
  id: 41,
  floor: 1,
  time: 1764000000,
  authorId: 7,
  author: TiebaUser(
    id: 7,
    name: 'alice',
    nameShow: '爱丽丝',
    ipAddress: '陕西',
    levelId: 12,
  ),
  content: [RichTextNode('主楼正文')],
  agree: TiebaAgree(agreeNum: 2),
);

const _previewSubPosts = [
  TiebaSubPost(
    id: 101,
    time: 1764000060,
    authorId: 7,
    author: TiebaUser(id: 7, name: 'alice', nameShow: '爱丽丝'),
    content: [RichTextNode('楼主补一句楼中楼')],
  ),
  TiebaSubPost(
    id: 102,
    time: 1764000120,
    authorId: 8,
    author: TiebaUser(id: 8, name: 'bob_id', nameShow: '鲍勃'),
    content: [
      RichTextNode('附议 '),
      RichImageNode(
        url: 'https://example.com/a.jpg',
        originUrl: 'https://example.com/a.jpg',
      ),
    ],
  ),
];

const _postWithSubPosts = TiebaPost(
  id: 43,
  floor: 5,
  time: 1764000000,
  authorId: 9,
  author: TiebaUser(
    id: 9,
    name: 'carol',
    nameShow: '卡罗尔',
    ipAddress: '浙江',
    levelId: 9,
  ),
  content: [RichTextNode('带楼中楼预览的回复')],
  subPostNumber: 5,
  subPosts: _previewSubPosts,
  agree: TiebaAgree(agreeNum: 3),
);

class _FakeMergedThreadRepo extends TiebaRepo {
  _FakeMergedThreadRepo({
    required super.api,
    required super.store,
    required super.settings,
    required super.db,
    required super.mediaSaver,
  });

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
    return const ThreadPageResult(
      thread: TiebaThread(
        id: 900,
        threadId: 900,
        title: '融合模式楼中楼预览测试帖',
        forumId: 1,
        forumName: '测试',
        replyNum: 5,
      ),
      forum: TiebaForum(id: 1, name: '测试'),
      page: TiebaPageInfo(currentPage: 1, totalPage: 1, hasMore: false),
      firstFloorPost: _firstFloorPost,
      posts: [_firstFloorPost, _postWithSubPosts],
    );
  }
}

Future<FrostedSettings> _host(
  WidgetTester tester,
  Widget tile, {
  CommentStyle style = CommentStyle.card,
  bool showBothUsernameAndNickname = false,
  Brightness brightness = Brightness.light,
  double spacing = 1.0,
}) async {
  SharedPreferences.setMockInitialValues({
    'comment_style': style.index,
    'show_both_username_and_nickname': showBothUsernameAndNickname,
    'comment_spacing': spacing,
  });
  final settings = FrostedSettings(await SharedPreferences.getInstance());
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(393, 900)),
        child: ChangeNotifierProvider<FrostedSettings>.value(
          value: settings,
          child: Theme(
            data: frostedTheme(
              brightness: brightness,
              accentArgb: defaultAccent.toARGB32(),
            ),
            child: Overlay(
              initialEntries: [
                OverlayEntry(
                  builder: (_) => SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: tile,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return settings;
}

void main() {
  testWidgets('融合样式：铺在页面上、发帖地可见、无内联预览时回退查看全部条', (tester) async {
    var subPosts = 0;
    await _host(
      tester,
      PostTile(
        post: _post,
        onSubPostsTap: () => subPosts++,
        onMoreTap: () {},
      ),
      style: CommentStyle.merged,
    );

    expect(find.byType(FrostedCard), findsNothing);
    expect(find.textContaining('陕西'), findsOneWidget);
    expect(
      find.text('查看全部 ${_post.subPostNumber} 条回复'),
      findsOneWidget,
    );
    // 融合样式与卡片样式同样带等级徽标（少了卡面，不该少了信息）。
    expect(find.text('Lv.12'), findsOneWidget);

    // 融合样式字号与卡片式回复对齐（作者/回复 15pt，元信息 13pt，查看全部 13pt）。
    expect(
      tester.widget<Text>(find.text('爱丽丝')).style?.fontSize,
      closeTo(15.0, 0.01),
    );
    expect(
      tester.widget<Text>(find.text('爱丽丝')).style?.fontWeight,
      FontWeight.w600,
    );
    expect(
      tester.widget<TiebaRichContent>(find.byType(TiebaRichContent)).style?.fontSize,
      closeTo(15.0, 0.01),
    );
    // 元信息（@ID · 楼层 · 时间 · IP属地）与卡片样式同字号：footnote 13pt。
    expect(
      tester.widget<Text>(find.textContaining('陕西')).style?.fontSize,
      closeTo(13.0, 0.01),
    );
    expect(
      tester.widget<Text>(find.text('查看全部 4 条回复')).style?.fontSize,
      closeTo(13.0, 0.01),
    );

    await tester.tap(find.text('查看全部 4 条回复'));
    await tester.pump();
    expect(subPosts, 1);
  });

  testWidgets('融合样式：与卡片模式一样在一级楼层直接展示楼中楼预览与查看全部', (
    tester,
  ) async {
    var subPosts = 0;
    final settings = await _host(
      tester,
      PostTile(
        post: _postWithSubPosts,
        lzUserId: 7,
        onSubPostsTap: () => subPosts++,
        onMoreTap: () {},
      ),
      style: CommentStyle.merged,
      showBothUsernameAndNickname: true,
    );

    expect(find.byType(FrostedCard), findsNothing);
    expect(
      find.textContaining('楼主补一句楼中楼', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('[楼主]', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('鲍勃 @bob_id：附议 [图片]', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('查看全部 5 条回复'), findsOneWidget);

    // 楼中楼预览块应使用相对页面抬升一级的 SurfaceLevel.card。
    final subScope = tester.widget<SurfaceScope>(find.byType(SurfaceScope));
    expect(subScope.level, SurfaceLevel.card);

    // 楼中楼预览字号默认 15pt，并响应楼中楼分类微调。
    final firstLine = find.textContaining('楼主补一句楼中楼', findRichText: true);
    final firstLineText = find.ancestor(
      of: firstLine,
      matching: find.byType(Text),
    );
    expect(
      tester.widget<Text>(firstLineText).textSpan?.style?.fontSize,
      closeTo(15.0, 0.01),
    );
    await settings.adjustFontTuning(FontCategory.subpost, scaleSteps: 2);
    await tester.pump();
    expect(
      tester.widget<Text>(firstLineText).textSpan?.style?.fontSize,
      closeTo(15.0 * 1.1, 0.01),
    );

    // 点预览内容与点「查看全部」都能进入楼中楼详情页。
    await tester.tap(firstLine);
    await tester.pump();
    expect(subPosts, 1);

    await tester.tap(find.text('查看全部 5 条回复'));
    await tester.pump();
    expect(subPosts, 2);
  });

  testWidgets('卡片与融合样式的楼中楼预览块背景都按 Monet 取色', (tester) async {
    final scheme = frostedTheme(
      brightness: Brightness.light,
      accentArgb: defaultAccent.toARGB32(),
    ).colorScheme;

    for (final style in CommentStyle.values) {
      await _host(
        tester,
        PostTile(
          post: _postWithSubPosts,
          lzUserId: 7,
          onSubPostsTap: () {},
          onMoreTap: () {},
        ),
        style: style,
      );
      final level = style == CommentStyle.merged
          ? SurfaceLevel.card
          : SurfaceLevel.block;
      final expected = monetSubPostSurface(scheme, level);
      expect(expected, isNot(equals(level.colorOf(scheme))));
      expect(
        find.byWidgetPredicate(
          (w) => w is FrostedTapSurface && w.fill == expected,
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('楼中楼卡片样式背景也按 Monet 取色', (tester) async {
    const sub = TiebaSubPost(
      id: 99,
      time: 1764000000,
      author: TiebaUser(id: 7, name: 'alice', nameShow: '爱丽丝'),
      content: [RichTextNode('楼中楼回复正文')],
    );
    final scheme = frostedTheme(
      brightness: Brightness.light,
      accentArgb: defaultAccent.toARGB32(),
    ).colorScheme;
    await _host(tester, const SubPostTile(subPost: sub));

    final card = tester.widget<FrostedCard>(find.byType(FrostedCard));
    expect(card.fill, monetSubPostSurface(scheme, SurfaceLevel.card));
  });

  testWidgets('融合样式：全部楼中楼已在预览中展示时不重复显示查看全部，且仍可点击进入', (
    tester,
  ) async {
    var subPosts = 0;
    final postAllVisible = _postWithSubPosts.copyWith(subPostNumber: 2);
    await _host(
      tester,
      PostTile(
        post: postAllVisible,
        lzUserId: 7,
        onSubPostsTap: () => subPosts++,
      ),
      style: CommentStyle.merged,
    );

    final firstLine = find.textContaining('楼主补一句楼中楼', findRichText: true);
    expect(firstLine, findsOneWidget);
    expect(find.textContaining('附议 [图片]', findRichText: true), findsOneWidget);
    expect(find.text('查看全部 2 条回复'), findsNothing);

    await tester.tap(firstLine);
    await tester.pump();
    expect(subPosts, 1);
  });

  testWidgets('融合样式：ThreadPage 一级页面可直接看到楼中楼回复内容', (tester) async {
    SharedPreferences.setMockInitialValues({
      'comment_style': CommentStyle.merged.index,
    });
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
    final repo = _FakeMergedThreadRepo(
      api: api,
      store: store,
      settings: settings,
      db: db,
      mediaSaver: MediaSaver(Dio()),
    );

    await tester.binding.setSurfaceSize(const Size(400, 900));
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
            brightness: Brightness.dark,
            accentArgb: defaultAccent.toARGB32(),
          ),
          builder: (context, child) => ViewScope(
            size: const Size(400, 900),
            isMobile: true,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const ThreadPage(threadId: 900, forumName: '测试'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 首楼保持一张卡片，普通回复铺在页面上并直接展示楼中楼回复预览。
    expect(find.byType(FrostedCard), findsOneWidget);
    expect(find.text('带楼中楼预览的回复'), findsOneWidget);
    expect(
      find.textContaining('楼主补一句楼中楼', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('鲍勃：附议 [图片]', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('查看全部 5 条回复'), findsOneWidget);
  });

  testWidgets('楼中楼融合样式与卡片式保持 15pt 并响应分类字号微调', (tester) async {
    const sub = TiebaSubPost(
      id: 99,
      time: 1764000000,
      author: TiebaUser(id: 7, name: 'alice', nameShow: '爱丽丝', ipAddress: '陕西'),
      content: [RichTextNode('楼中楼回复正文')],
    );
    final settings = await _host(
      tester,
      const SubPostTile(subPost: sub),
      style: CommentStyle.merged,
    );

    expect(
      tester.widget<Text>(find.text('爱丽丝')).style?.fontSize,
      closeTo(15.0, 0.01),
    );
    expect(
      tester.widget<TiebaRichContent>(find.byType(TiebaRichContent)).style?.fontSize,
      closeTo(15.0, 0.01),
    );
    expect(
      tester.widget<Text>(find.textContaining('陕西')).style?.fontSize,
      closeTo(12.0, 0.01),
    );

    await settings.adjustFontTuning(FontCategory.subpost, scaleSteps: 2);
    await tester.pump();
    expect(
      tester.widget<TiebaRichContent>(find.byType(TiebaRichContent)).style?.fontSize,
      closeTo(15.0 * 1.1, 0.01),
    );
  });

  testWidgets('融合样式下首楼仍是一张卡片', (tester) async {
    await _host(
      tester,
      PostTile(
        post: _firstFloorPost,
        isFirstFloor: true,
        onMoreTap: () {},
        onReplyTap: () {},
      ),
      style: CommentStyle.merged,
    );

    expect(find.byType(FrostedCard), findsOneWidget);
    expect(find.text('主楼正文'), findsOneWidget);
    expect(find.text('Lv.12'), findsOneWidget);
    expect(find.textContaining('陕西'), findsOneWidget);
  });

  testWidgets('楼中楼页顶部那块普通楼层跟随融合排版且不重复展开楼中楼预览', (
    tester,
  ) async {
    await _host(
      tester,
      PostTile(
        post: _postWithSubPosts,
        isFirstFloor: true,
        onMoreTap: () {},
        onReplyTap: () {},
      ),
      style: CommentStyle.merged,
    );

    expect(find.byType(FrostedCard), findsNothing);
    expect(find.text('带楼中楼预览的回复'), findsOneWidget);
    expect(
      find.textContaining('楼主补一句楼中楼', findRichText: true),
      findsNothing,
    );
    expect(find.text('查看全部 5 条回复'), findsNothing);
  });

  testWidgets('卡片样式保持原样：卡片、发帖地、等级徽标与回复入口都在', (tester) async {
    await _host(tester, PostTile(post: _post, onMoreTap: () {}));

    expect(find.byType(FrostedCard), findsOneWidget);
    expect(find.textContaining('陕西'), findsOneWidget);
    expect(find.text('Lv.12'), findsOneWidget);
    expect(find.text('查看全部 4 条回复'), findsOneWidget);
  });

  testWidgets('融合样式的 ID、时间、IP 与卡片样式同文案、同字号、同位置', (tester) async {
    Future<
      ({
        String text,
        double? size,
        Rect meta,
        Rect name,
        Rect body,
      })
    >
    readMeta(CommentStyle style) async {
      await _host(
        tester,
        PostTile(post: _post, onMoreTap: () {}),
        style: style,
        showBothUsernameAndNickname: true,
      );
      final meta = find.textContaining('陕西');
      final name = find.text('爱丽丝');
      final widget = tester.widget<Text>(meta);
      return (
        text: widget.data ?? '',
        size: widget.style?.fontSize,
        meta: tester.getRect(meta),
        name: tester.getRect(name),
        body: tester.getRect(find.text('评论区正文')),
      );
    }

    final card = await readMeta(CommentStyle.card);
    final merged = await readMeta(CommentStyle.merged);

    // 同一份文案：@用户名 · 楼层 · 时间 · IP属地（时间统一走 formatTiebaTime）。
    expect(merged.text, card.text);
    expect(card.text, contains('@alice'));
    expect(card.text, contains('4楼'));
    expect(card.text, contains('陕西'));
    // 同字号（footnote 13pt，不再是融合样式自己的 caption1 12pt）。
    expect(merged.size, closeTo(13.0, 0.01));
    expect(merged.size, card.size);
    // 同位置：贴在昵称正下方、正文之上，而不是沉到点赞那一行去。
    expect(merged.meta.left, closeTo(merged.name.left, 0.5));
    expect(card.meta.left, closeTo(card.name.left, 0.5));
    expect(merged.meta.top, greaterThan(merged.name.bottom - 1));
    expect(card.meta.top, greaterThan(card.name.bottom - 1));
    expect(
      merged.meta.bottom,
      lessThanOrEqualTo(merged.body.top + 0.5),
      reason: '融合样式的元信息要在正文上方',
    );
    expect(card.meta.bottom, lessThanOrEqualTo(card.body.top + 0.5));
  });

  testWidgets('融合样式的昵称与元信息不再隔着一大截', (tester) async {
    // onMoreTap 给上：以前「…」按钮默认 40dp 点击区会把昵称行顶高，
    // 昵称与下面那行 ID/时间/IP 之间就空出一大截。
    await _host(
      tester,
      PostTile(post: _post, onMoreTap: () {}),
      style: CommentStyle.merged,
    );

    final name = tester.getRect(find.text('爱丽丝'));
    final meta = tester.getRect(find.textContaining('陕西'));
    final gap = meta.top - name.bottom;
    expect(gap, lessThan(6), reason: '实际间隔 $gap，被撑高时是 20dp 以上');
    expect(find.text('Lv.12'), findsOneWidget, reason: '等级徽标要保留');
  });

  test('楼层之间的间隙：卡片比融合更紧，且都比原来收小', () {
    // 间隙是列表分隔条的高度，直接断言口径，不去截图比像素。
    expect(floorGapFor(CommentStyle.card), 8);
    expect(floorGapFor(CommentStyle.merged), 14);
    expect(floorGapFor(CommentStyle.card), lessThan(10), reason: '原来 10');
    expect(floorGapFor(CommentStyle.merged), lessThan(18), reason: '原来 18');
  });

  test('单楼留白与楼间距按松紧缩放，100% 就是原来那套', () {
    expect(
      floorCardPaddingFor(1),
      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
    expect(floorCardPaddingFor(0.5).top, 6);
    expect(floorCardPaddingFor(1.5).top, 18);
    // 水平内边距不跟松紧走，否则楼层的左右留白会跟着变。
    expect(floorCardPaddingFor(1.5).left, 12);
    expect(floorMergedPaddingFor(1).top, 1);
    expect(floorMergedPaddingFor(1.6).top, closeTo(1.6, 0.001));
    expect(floorHeaderGap, 8);
    expect(floorBodyGap, 8);
  });

  test('松紧会把楼间距一起放大缩小', () {
    expect(floorGapFor(CommentStyle.card, 1), 8);
    expect(floorGapFor(CommentStyle.card, 1.5), 12);
    expect(floorGapFor(CommentStyle.merged, 1), 14);
    expect(floorGapFor(CommentStyle.merged, 0.5), 7);
  });

  test('评论区松紧落盘、夹在 0.7～1.6 之间', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = FrostedSettings(prefs);
    expect(settings.commentSpacing, 1.0, reason: '默认就是当前这套间距');

    await settings.setCommentSpacing(1.25);
    expect(settings.commentSpacing, closeTo(1.25, 0.001));
    expect(prefs.getDouble('comment_spacing'), closeTo(1.25, 0.001));
    expect(FrostedSettings(prefs).commentSpacing, closeTo(1.25, 0.001));

    await settings.setCommentSpacing(9);
    expect(settings.commentSpacing, maxCommentSpacing);
    await settings.setCommentSpacing(0.1);
    expect(settings.commentSpacing, minCommentSpacing);
  });

  testWidgets('松紧会真的改变楼层高度', (tester) async {
    Future<double> heightAt(double spacing) async {
      await _host(
        tester,
        PostTile(
          post: _post,
          onReplyTap: () {},
          onAgreeTap: () {},
          onMoreTap: () {},
        ),
        style: CommentStyle.merged,
        spacing: spacing,
      );
      return tester.getSize(find.byType(PostTile)).height;
    }

    final tight = await heightAt(0.7);
    final normal = await heightAt(1.0);
    final loose = await heightAt(1.6);
    expect(normal, greaterThan(tight));
    expect(loose, greaterThan(normal));
  });

  testWidgets('融合样式也有回复按钮，点了走 onReplyTap', (tester) async {
    var replies = 0;
    await _host(
      tester,
      PostTile(
        post: _post,
        replyCount: 6,
        onReplyTap: () => replies++,
        onMoreTap: () {},
      ),
      style: CommentStyle.merged,
    );

    final reply = find.text('回复');
    expect(reply, findsOneWidget);
    expect(find.text('6'), findsOneWidget, reason: '计数单独占一个固定字位');
    await tester.tap(reply);
    await tester.pump();
    expect(replies, 1);
    // 与点赞同一行，且在点赞左边。
    final like = find.text('赞');
    expect(tester.getRect(reply).right, lessThanOrEqualTo(tester.getRect(like).left));
  });

  testWidgets('融合样式在隐藏回帖时不显示回复按钮', (tester) async {
    await _host(
      tester,
      PostTile(post: _post, onMoreTap: () {}),
      style: CommentStyle.merged,
    );

    // 楼中楼的「查看全部 … 条回复」不算回复入口。
    expect(find.text('回复'), findsNothing);
  });

  testWidgets('每一楼的回复与赞落在同一列：有没有计数都不挪位', (tester) async {
    // 上边一层没有任何计数，下边一层回复 12、赞 9：两层的按钮必须对齐。
    const bare = TiebaPost(
      id: 51,
      floor: 2,
      authorId: 7,
      author: TiebaUser(id: 7, name: 'alice', nameShow: '爱丽丝'),
      content: [RichTextNode('没有计数')],
    );
    const counted = TiebaPost(
      id: 52,
      floor: 3,
      authorId: 7,
      author: TiebaUser(id: 7, name: 'alice', nameShow: '爱丽丝'),
      content: [RichTextNode('有计数')],
      subPostNumber: 12,
      agree: TiebaAgree(agreeNum: 9),
    );

    await _host(
      tester,
      Column(
        children: [
          PostTile(
            key: const ValueKey('bare'),
            post: bare,
            onReplyTap: () {},
            onAgreeTap: () {},
            onMoreTap: () {},
          ),
          PostTile(
            key: const ValueKey('counted'),
            post: counted,
            onReplyTap: () {},
            onAgreeTap: () {},
            onMoreTap: () {},
          ),
        ],
      ),
      style: CommentStyle.merged,
    );

    double xOf(String tile, String label) => tester
        .getRect(
          find.descendant(
            of: find.byKey(ValueKey(tile)),
            matching: find.text(label),
          ),
        )
        .left;

    expect(xOf('bare', '回复'), closeTo(xOf('counted', '回复'), 0.5));
    expect(xOf('bare', '赞'), closeTo(xOf('counted', '赞'), 0.5));
  });

  test('评论区样式写入 SharedPreferences 后可读回', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = FrostedSettings(prefs);
    expect(settings.commentStyle, CommentStyle.card);

    await settings.setCommentStyle(CommentStyle.merged);
    expect(prefs.getInt('comment_style'), CommentStyle.merged.index);
    expect(
      FrostedSettings(prefs).commentStyle,
      CommentStyle.merged,
    );
  });

  test('楼中楼分页：has_more 为 0 时仍按 total_page 继续翻页', () {
    const page = TiebaPageInfo(totalPage: 99, currentPage: 1);
    expect(page.hasMore, isFalse);
    expect(page.hasMoreAfter(1), isTrue);
    expect(page.hasMoreAfter(98), isTrue);
    expect(page.hasMoreAfter(99), isFalse);

    const singlePage = TiebaPageInfo(totalPage: 1, currentPage: 1);
    expect(singlePage.hasMoreAfter(1), isFalse);

    const serverSaysMore = TiebaPageInfo(totalPage: 1, hasMore: true);
    expect(serverSaysMore.hasMoreAfter(1), isTrue);
  });
}
