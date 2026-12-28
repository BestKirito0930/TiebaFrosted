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
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/pages/subposts_page.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/common.dart';
import 'package:tieba_frosted/ui/widgets/post_tile.dart';
import 'package:tieba_frosted/ui/widgets/reply_sheet.dart';
import 'package:tieba_frosted/ui/widgets/subpost_tile.dart';

const _parentPost = TiebaPost(
  id: 1002,
  floor: 2,
  time: 1764000060,
  authorId: 200,
  author: TiebaUser(
    id: 200,
    name: 'u2',
    nameShow: '二楼吧友',
    ipAddress: '江苏',
    levelId: 8,
  ),
  content: [RichTextNode('首层原评论正文')],
  subPostNumber: 2,
  agree: TiebaAgree(agreeNum: 3),
);

const _subPosts = [
  TiebaSubPost(
    id: 9001,
    time: 1764000120,
    authorId: 300,
    author: TiebaUser(id: 300, name: 'u3', nameShow: '路人甲', ipAddress: '浙江'),
    content: [RichTextNode('二级回复一')],
    agree: TiebaAgree(agreeNum: 1),
  ),
  TiebaSubPost(
    id: 9002,
    time: 1764000180,
    authorId: 200,
    author: TiebaUser(id: 200, name: 'u2', nameShow: '二楼吧友'),
    content: [RichTextNode('二级回复二')],
  ),
];

class _FakeSubPostsRepo extends TiebaRepo {
  _FakeSubPostsRepo({
    required super.api,
    required super.store,
    required super.settings,
    required super.db,
    required super.mediaSaver,
  });

  @override
  bool get isLoggedIn => true;

  @override
  Future<void> ensureWritableSession() async {}

  @override
  Future<SubPostsPageResult> getSubPosts({
    required int threadId,
    required int postId,
    int subPostId = 0,
    int page = 1,
    int forumId = 0,
  }) async {
    return const SubPostsPageResult(
      post: _parentPost,
      subPosts: _subPosts,
      page: TiebaPageInfo(
        currentPage: 1,
        totalPage: 1,
        totalCount: 2,
        hasMore: false,
      ),
      tbs: 'tbs_sub',
    );
  }
}

class _TestEnv {
  _TestEnv({
    required this.settings,
    required this.store,
    required this.db,
    required this.repo,
  });

  final FrostedSettings settings;
  final FrostedStore store;
  final LocalDb db;
  final _FakeSubPostsRepo repo;
}

Future<_TestEnv> _createEnv({required CommentStyle style}) async {
  SharedPreferences.setMockInitialValues({
    'comment_style': style.index,
    'post_or_reply_warning': false,
    'hide_reply_composer': false,
  });
  final prefs = await SharedPreferences.getInstance();
  final settings = FrostedSettings(prefs);
  final db = LocalDb.inMemory();
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
  await store.init();
  final api = TiebaApi(
    device: TiebaDevice.ephemeral(),
    credentialProvider: () =>
        (bduss: 'B', stoken: 'S', tbs: 'T', uid: '1', zid: 'Z', webCookie: ''),
  );
  final repo = _FakeSubPostsRepo(
    api: api,
    store: store,
    settings: settings,
    db: db,
    mediaSaver: MediaSaver(Dio()),
  );
  return _TestEnv(settings: settings, store: store, db: db, repo: repo);
}

Widget _buildHost(
  _TestEnv env, {
  required Size size,
  Brightness brightness = Brightness.light,
}) {
  return MultiProvider(
    providers: [
      Provider<LocalDb>.value(value: env.db),
      ChangeNotifierProvider<FrostedSettings>.value(value: env.settings),
      ChangeNotifierProvider<FrostedStore>.value(value: env.store),
      Provider<TiebaRepo>.value(value: env.repo),
    ],
    child: MediaQuery(
      data: MediaQueryData(
        size: size,
        padding: const EdgeInsets.only(top: 44, bottom: 24),
        viewPadding: const EdgeInsets.only(top: 44, bottom: 24),
      ),
      child: PrismApp(
        theme: frostedTheme(
          brightness: brightness,
          accentArgb: defaultAccent.toARGB32(),
        ),
        liquidGlass: null,
        localizationsDelegates: FrostedUiLocalizations.delegates,
        supportedLocales: const [Locale('zh', 'CN')],
        locale: const Locale('zh', 'CN'),
        builder: (context, child) => ViewScope(
          size: size,
          isMobile: size.shortestSide < 600,
          child: child ?? const SizedBox.shrink(),
        ),
        home: SubPostsPage(
          key: ValueKey('subposts-$size-$brightness'),
          threadId: 900,
          postId: 1002,
          forumId: 7,
          forumName: '测试',
          lzUserId: 200,
        ),
      ),
    ),
  );
}

Future<_TestEnv> _pumpSubPosts(
  WidgetTester tester, {
  required CommentStyle style,
  Size size = const Size(412, 915),
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final env = await _createEnv(style: style);
  await tester.pumpWidget(_buildHost(env, size: size, brightness: brightness));
  await tester.pumpAndSettle();
  return env;
}

void main() {
  testWidgets('融合模式：展开页首层评论为卡片，二级回复收进轻量内层面板', (tester) async {
    await _pumpSubPosts(tester, style: CommentStyle.merged);

    // 首层评论使用完整卡片容器与卡片样式排版。
    final parentFinder = find.byKey(const ValueKey('subposts-parent-floor'));
    expect(parentFinder, findsOneWidget);
    expect(
      tester.widget<PostTile>(parentFinder).commentStyle,
      CommentStyle.card,
    );
    final parentCard = find.descendant(
      of: parentFinder,
      matching: find.byType(FrostedCard),
    );
    expect(parentCard, findsOneWidget);
    expect(find.text('首层原评论正文'), findsOneWidget);
    expect(find.text('共 2 条楼中楼'), findsOneWidget);

    // 二级回复统一收在内层 Monet 面板里，逐条保持轻量的融合行样式。
    final panelFinder = find.byKey(const ValueKey('merged-subposts-nested'));
    expect(panelFinder, findsOneWidget);
    final panel = tester.widget<DecoratedSliver>(panelFinder);
    final decoration = panel.decoration as ShapeDecoration;
    final ctx = tester.element(find.byType(SubPostsPage));
    final scheme = Theme.of(ctx).colorScheme;
    final expectedFill = monetSubPostSurface(
      scheme,
      SurfaceLevel.card,
      isM3: ctx.isM3,
    );
    expect(decoration.color, expectedFill);
    expect(
      decoration.color,
      isNot(SurfaceLevel.card.colorOf(scheme, m3: ctx.isM3)),
      reason: '内层面板应使用 Monet 取色，而不是普通卡片底色',
    );
    expect(
      find.ancestor(of: find.text('二级回复一'), matching: panelFinder),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: find.text('二级回复二'), matching: panelFinder),
      findsOneWidget,
    );
    for (final id in [9001, 9002]) {
      final tile = find.byKey(ValueKey('sub-$id'));
      expect(tile, findsOneWidget);
      expect(
        tester.widget<SubPostTile>(tile).commentStyle,
        CommentStyle.merged,
      );
      expect(
        find.descendant(of: tile, matching: find.byType(FrostedCard)),
        findsNothing,
        reason: '二级回复不应再单独套一张卡片',
      );
      final scopes = tester.widgetList<SurfaceScope>(
        find.ancestor(of: tile, matching: find.byType(SurfaceScope)),
      );
      expect(
        scopes.any((scope) => scope.level == SurfaceLevel.card),
        isTrue,
        reason: '二级回复应位于抬升后的内层 SurfaceScope 中',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('融合模式：二级回复的点击、回复、作者与表态回调保持接线', (tester) async {
    await _pumpSubPosts(tester, style: CommentStyle.merged);
    final tile = tester.widget<SubPostTile>(
      find.byKey(const ValueKey('sub-9001')),
    );
    expect(tile.onReplyTap, isNotNull);
    expect(tile.onLongPress, isNotNull);
    expect(tile.onAuthorTap, isNotNull);
    expect(tile.onAgreeTap, isNotNull);
    expect(tile.onDisagreeTap, isNotNull);
    expect(tile.onLinkTap, isNotNull);
    expect(tile.onAtTap, isNotNull);
    expect(tile.onImageTap, isNotNull);

    await tester.tap(find.text('二级回复一'));
    await tester.pumpAndSettle();
    expect(find.byType(ReplySheet), findsOneWidget);
    expect(find.text('回复 路人甲'), findsOneWidget);
  });

  testWidgets('卡片模式：首层与二级仍各自是卡片，不出现融合内层面板', (tester) async {
    await _pumpSubPosts(tester, style: CommentStyle.card);
    final parentFinder = find.byKey(const ValueKey('subposts-parent-floor'));
    expect(
      tester.widget<PostTile>(parentFinder).commentStyle,
      CommentStyle.card,
    );
    expect(find.byType(FrostedCard), findsNWidgets(3));
    expect(find.byKey(const ValueKey('merged-subposts-nested')), findsNothing);
    for (final id in [9001, 9002]) {
      final tile = find.byKey(ValueKey('sub-$id'));
      expect(tester.widget<SubPostTile>(tile).commentStyle, CommentStyle.card);
      expect(
        find.descendant(of: tile, matching: find.byType(FrostedCard)),
        findsOneWidget,
      );
    }
    expect(find.text('首层原评论正文'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('融合模式首层卡片与内层面板适配手机和平板尺寸且无布局溢出', (tester) async {
    for (final size in const [
      Size(412, 915),
      Size(1280, 800),
      Size(800, 1280),
    ]) {
      final env = await _createEnv(style: CommentStyle.merged);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_buildHost(env, size: size));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: '$size 不应出现布局异常');
      final parentCard = tester.getRect(
        find.descendant(
          of: find.byKey(const ValueKey('subposts-parent-floor')),
          matching: find.byType(FrostedCard),
        ),
      );
      final reply = tester.getRect(find.byKey(const ValueKey('sub-9001')));
      expect(parentCard.left, closeTo(14, 0.5), reason: '$size');
      expect(parentCard.right, closeTo(size.width - 14, 0.5), reason: '$size');
      // 二级回复仅由内层面板统一留出 10dp 内边距，没有额外的固定左缩进。
      expect(reply.left, closeTo(parentCard.left + 10, 0.5), reason: '$size');
      expect(reply.right, closeTo(parentCard.right - 10, 0.5), reason: '$size');
      expect(reply.width, lessThan(parentCard.width), reason: '$size');
    }
  });
}
