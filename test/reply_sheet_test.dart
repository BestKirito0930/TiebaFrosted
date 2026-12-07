import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/core/device.dart';
import 'package:tieba_frosted/core/emoticons.dart';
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
import 'package:tieba_frosted/ui/pages/thread_page.dart';
import 'package:tieba_frosted/ui/routes.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/common.dart';
import 'package:tieba_frosted/ui/widgets/frosted_half_sheet.dart';
import 'package:tieba_frosted/ui/widgets/reply_sheet.dart';

class _ReplyCall {
  const _ReplyCall({
    required this.forumId,
    required this.forumName,
    required this.threadId,
    required this.content,
    this.quotePostId,
    this.subPostId,
    this.replyUid,
  });

  final int forumId;
  final String forumName;
  final int threadId;
  final String content;
  final int? quotePostId;
  final int? subPostId;
  final int? replyUid;
}

class _FakeReplyRepo extends TiebaRepo {
  _FakeReplyRepo({
    required super.api,
    required super.store,
    required super.settings,
    required super.db,
    required super.mediaSaver,
  });

  final List<_ReplyCall> replies = [];

  @override
  bool get isLoggedIn => true;

  @override
  Future<void> ensureWritableSession() async {}

  @override
  Future<void> reply({
    required int forumId,
    required String forumName,
    required int threadId,
    required String content,
    int? quotePostId,
    int? subPostId,
    int? replyUid,
    String? tbsOverride,
  }) async {
    replies.add(
      _ReplyCall(
        forumId: forumId,
        forumName: forumName,
        threadId: threadId,
        content: content,
        quotePostId: quotePostId,
        subPostId: subPostId,
        replyUid: replyUid,
      ),
    );
  }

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
    const firstFloor = TiebaPost(
      id: 1001,
      floor: 1,
      time: 1764000000,
      authorId: 100,
      author: TiebaUser(id: 100, name: 'lz', nameShow: '楼主'),
      content: [RichTextNode('主楼正文内容')],
    );
    const secondFloor = TiebaPost(
      id: 1002,
      floor: 2,
      time: 1764000060,
      authorId: 200,
      author: TiebaUser(id: 200, name: 'u2', nameShow: '二楼吧友'),
      content: [RichTextNode('这是二楼的评论内容，用来测试引用预览')],
      subPostNumber: 1,
    );
    return const ThreadPageResult(
      thread: TiebaThread(
        id: 888,
        threadId: 888,
        title: '半屏回复测试帖',
        forumId: 7,
        forumName: '测试',
        replyNum: 1,
      ),
      forum: TiebaForum(id: 7, name: '测试'),
      page: TiebaPageInfo(currentPage: 1, totalPage: 1, hasMore: false),
      firstFloorPost: firstFloor,
      posts: [firstFloor, secondFloor],
      tbs: 'tbs_test',
    );
  }

  @override
  Future<SubPostsPageResult> getSubPosts({
    required int threadId,
    required int postId,
    int subPostId = 0,
    int page = 1,
    int forumId = 0,
  }) async {
    const parent = TiebaPost(
      id: 1002,
      floor: 2,
      time: 1764000060,
      authorId: 200,
      author: TiebaUser(id: 200, name: 'u2', nameShow: '二楼吧友'),
      content: [RichTextNode('二楼原话内容')],
      subPostNumber: 1,
    );
    const sub = TiebaSubPost(
      id: 9001,
      time: 1764000120,
      author: TiebaUser(id: 300, name: 'u3', nameShow: '路人甲'),
      content: [RichTextNode('路人甲的楼中楼回复')],
    );
    return const SubPostsPageResult(
      post: parent,
      subPosts: [sub],
      page: TiebaPageInfo(
        currentPage: 1,
        totalPage: 1,
        totalCount: 1,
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
  final _FakeReplyRepo repo;
}

Future<_TestEnv> _createEnv({bool warningEnabled = false}) async {
  SharedPreferences.setMockInitialValues({
    'post_or_reply_warning': warningEnabled,
  });
  final prefs = await SharedPreferences.getInstance();
  final settings = FrostedSettings(prefs);
  final db = LocalDb.inMemory();
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
  await store.init();
  final api = TiebaApi(
    device: TiebaDevice.ephemeral(),
    credentialProvider: () => (
      bduss: 'B',
      stoken: 'S',
      tbs: 'T',
      uid: '1',
      zid: 'Z',
      webCookie: '',
    ),
  );
  final repo = _FakeReplyRepo(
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
  required Widget home,
  Size size = const Size(412, 915),
  EdgeInsets padding = const EdgeInsets.only(top: 44, bottom: 24),
  EdgeInsets viewInsets = EdgeInsets.zero,
  Brightness brightness = Brightness.dark,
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
        padding: padding,
        viewPadding: padding,
        viewInsets: viewInsets,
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
        home: home,
      ),
    ),
  );
}

Future<void> _sendBackGesture(
  WidgetTester tester,
  String method, {
  double progress = 0,
}) {
  final isGesture =
      method == 'startBackGesture' || method == 'updateBackGestureProgress';
  final args = isGesture
      ? <String, Object?>{
          'touchOffset': <double>[10, 400],
          'progress': progress,
          'swipeEdge': 0,
        }
      : null;
  unawaited(
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/backgesture',
      const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
      null,
    ),
  );
  return tester.pump();
}

void main() {
  group('HalfSheetPhysics 非线性物理与格式化', () {
    test('进场弹簧曲线严格非线性、起步迅捷、含克制过冲并精准落于 1.0', () {
      expect(HalfSheetPhysics.enterCurve.transform(0.0), 0.0);
      expect(HalfSheetPhysics.enterCurve.transform(1.0), closeTo(1.0, 1e-6));

      // t = 0.25 时已越过一半以上行程（显著快于线性 0.25）。
      final early = HalfSheetPhysics.enterCurve.transform(0.25);
      expect(early, greaterThan(0.55));

      // 采样全曲线，确认存在轻微柔和物理过冲（> 1.0 且不超过 3%）。
      var peak = 0.0;
      for (var i = 1; i < 100; i++) {
        final v = HalfSheetPhysics.enterCurve.transform(i / 100);
        if (v > peak) peak = v;
      }
      expect(peak, greaterThan(1.003));
      expect(peak, lessThan(1.03));
    });

    test('退场非线性曲线初段迅捷，且进场中途被打断时首帧零跳变', () {
      // 完整退场过半时已走完 > 75% 行程。
      final midExit = HalfSheetPhysics.resolveVisualProgress(
        raw: 0.5,
        status: AnimationStatus.reverse,
        direct: false,
        disableAnimations: false,
      );
      expect(midExit, lessThan(0.25));

      // 进场走到 raw = 0.4 时被打断：退场起点必须精确等于进场当前视觉进度。
      const cutRaw = 0.4;
      final enterVisual = HalfSheetPhysics.enterCurve.transform(cutRaw);
      final reverseStart = HalfSheetPhysics.resolveVisualProgress(
        raw: cutRaw,
        status: AnimationStatus.reverse,
        direct: false,
        disableAnimations: false,
        reverseStartRaw: cutRaw,
        reverseStartVisual: enterVisual,
      );
      expect(reverseStart, closeTo(enterVisual, 1e-6));

      final reverseEnd = HalfSheetPhysics.resolveVisualProgress(
        raw: 0.0,
        status: AnimationStatus.reverse,
        direct: false,
        disableAnimations: false,
        reverseStartRaw: cutRaw,
        reverseStartVisual: enterVisual,
      );
      expect(reverseEnd, closeTo(0.0, 1e-6));
    });

    test('橡皮筋函数呈递增阻尼且严格受上限约束', () {
      expect(HalfSheetPhysics.rubberBand(0), 0);
      expect(HalfSheetPhysics.rubberBand(-20), 0);

      final small = HalfSheetPhysics.rubberBand(20, extent: 72);
      final medium = HalfSheetPhysics.rubberBand(80, extent: 72);
      final huge = HalfSheetPhysics.rubberBand(2000, extent: 72);

      expect(small, greaterThan(0));
      expect(small, lessThan(20));
      expect(medium, greaterThan(small));
      expect(huge, lessThan(72));
    });

    test('楼中楼回复正文自动补齐前缀且不重复叠加', () {
      expect(
        formatReplySubmitContent(
          text: '同意',
          isSubPostTarget: false,
          replyUserName: '路人甲',
        ),
        '同意',
      );
      expect(
        formatReplySubmitContent(
          text: '同意',
          isSubPostTarget: true,
          replyUserName: '路人甲',
        ),
        '回复 路人甲 :同意',
      );
      expect(
        formatReplySubmitContent(
          text: '回复 路人甲 :同意',
          isSubPostTarget: true,
          replyUserName: '路人甲',
        ),
        '回复 路人甲 :同意',
      );
    });
  });

  group('半屏弹窗几何、非线性动效与手势', () {
    testWidgets('手机竖屏占底部半屏且进场呈现非线性弹性轨迹', (tester) async {
      const size = Size(412, 915);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final env = await _createEnv();
      await tester.pumpWidget(
        _buildHost(
          env,
          size: size,
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => unawaited(
                  openReply(
                    context,
                    forumId: 7,
                    forumName: '测试',
                    threadId: 888,
                  ),
                ),
                child: const Text('打开回复'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('打开回复'));
      await tester.pump();

      final card = find.byKey(const ValueKey('frosted-half-sheet-card'));
      expect(card, findsOneWidget);

      // 进场第 0 帧：位于底缘之下。
      final y0 = tester.getTopLeft(card).dy;
      await tester.pump(const Duration(milliseconds: 110));
      final yEarly = tester.getTopLeft(card).dy;
      await tester.pump(const Duration(milliseconds: 165));
      final yPeak = tester.getTopLeft(card).dy;
      await tester.pumpAndSettle();
      final rectSettled = tester.getRect(card);

      // 进场前 1/4 时长已大幅跃升（非线性初段加速），峰值出现微过冲（略高于落定顶边）。
      expect(y0 - yEarly, greaterThan((y0 - rectSettled.top) * 0.55));
      expect(yPeak, lessThan(rectSettled.top));

      // 落定后：贴底半屏，满宽 412，上方留出明显半透明背景。
      expect(rectSettled.left, closeTo(0, 0.5));
      expect(rectSettled.width, closeTo(412, 0.5));
      expect(rectSettled.bottom, closeTo(915, 0.5));
      expect(rectSettled.height, greaterThan(420));
      expect(rectSettled.height, lessThan(560));
      expect(rectSettled.top, greaterThan(350));

      // 点面板内部空白不关闭，点上方半透明遮罩关闭。
      await tester.tapAt(Offset(206, rectSettled.top + 30));
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsOneWidget);

      await tester.tapAt(const Offset(206, 120));
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsNothing);
    });

    testWidgets('平板宽屏居中限宽 640，横屏弹出软键盘零溢出', (tester) async {
      const tablet = Size(1280, 800);
      tester.view.physicalSize = tablet;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final env = await _createEnv();
      await tester.pumpWidget(
        _buildHost(
          env,
          size: tablet,
          padding: const EdgeInsets.only(top: 24, bottom: 16),
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => unawaited(
                  openReply(
                    context,
                    forumId: 7,
                    forumName: '测试',
                    threadId: 888,
                  ),
                ),
                child: const Text('打开回复'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开回复'));
      await tester.pumpAndSettle();

      final rect = tester.getRect(
        find.byKey(const ValueKey('frosted-half-sheet-card')),
      );
      expect(rect.width, closeTo(640, 0.5));
      expect(rect.left, closeTo(320, 1.0));
      expect(rect.bottom, closeTo(800, 0.5));
      expect(tester.takeException(), isNull);

      // 切到横屏 + 软键盘弹起并打开半屏回复框：自动收缩到安全高度，不能溢出。
      const landscape = Size(915, 412);
      tester.view.physicalSize = landscape;
      await tester.pumpWidget(
        _buildHost(
          env,
          size: landscape,
          padding: EdgeInsets.zero,
          viewInsets: const EdgeInsets.only(bottom: 180),
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => unawaited(
                  openReply(
                    context,
                    forumId: 7,
                    forumName: '测试',
                    threadId: 888,
                  ),
                ),
                child: const Text('打开回复'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsOneWidget);
      final landRect = tester.getRect(
        find.byKey(const ValueKey('frosted-half-sheet-card')),
      );
      expect(landRect.bottom, closeTo(412 - 180, 1.0));
      expect(landRect.top, greaterThanOrEqualTo(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('展开按钮与手柄拖拽支持半屏 ↔ 高档位切换、轻拉回弹与深拉关闭', (tester) async {
      const size = Size(412, 915);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final env = await _createEnv();
      await tester.pumpWidget(
        _buildHost(
          env,
          size: size,
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => unawaited(
                  openReply(
                    context,
                    forumId: 7,
                    forumName: '测试',
                    threadId: 888,
                  ),
                ),
                child: const Text('打开回复'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开回复'));
      await tester.pumpAndSettle();

      final card = find.byKey(const ValueKey('frosted-half-sheet-card'));
      final halfHeight = tester.getRect(card).height;

      // 点展开按钮：弹簧升至高档位。
      await tester.tap(find.byKey(const ValueKey('reply-sheet-expand')));
      await tester.pumpAndSettle();
      final expandedHeight = tester.getRect(card).height;
      expect(expandedHeight, greaterThan(halfHeight + 160));

      // 再点一次：弹簧收回半屏。
      await tester.tap(find.byKey(const ValueKey('reply-sheet-expand')));
      await tester.pumpAndSettle();
      expect(tester.getRect(card).height, closeTo(halfHeight, 2.0));

      // 在手柄上轻轻下拉 40dp 松手：弹性回弹不关闭。
      final handle = find.byType(FrostedHalfSheetHandle);
      await tester.drag(handle, const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsOneWidget);
      expect(tester.getRect(card).height, closeTo(halfHeight, 2.0));

      // 在手柄上大幅下拉 260dp：关闭半屏。
      await tester.drag(handle, const Offset(0, 260));
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsNothing);

      // 回归：从展开高档位一路下拉越过 55% 透明度阈值直到屏底，手势不中断且干净关闭。
      await tester.tap(find.text('打开回复'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reply-sheet-expand')));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(FrostedHalfSheetHandle),
        const Offset(0, 760),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsNothing);
    });

    testWidgets('预测性返回手势可平滑跟手并支持取消回弹与提交关闭', (tester) async {
      const size = Size(412, 915);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final env = await _createEnv();
      await tester.pumpWidget(
        _buildHost(
          env,
          size: size,
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => unawaited(
                  openReply(
                    context,
                    forumId: 7,
                    forumName: '测试',
                    threadId: 888,
                  ),
                ),
                child: const Text('打开回复'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开回复'));
      await tester.pumpAndSettle();

      final card = find.byKey(const ValueKey('frosted-half-sheet-card'));
      final settledTop = tester.getTopLeft(card).dy;

      // 开始系统预测性返回手势：面板随进度跟手下移。
      await _sendBackGesture(tester, 'startBackGesture', progress: 0.35);
      expect(tester.getTopLeft(card).dy, greaterThan(settledTop + 100));

      // 取消手势：弹簧回弹回原位。
      await _sendBackGesture(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsOneWidget);
      expect(tester.getTopLeft(card).dy, closeTo(settledTop, 1.0));

      // 再次手势并提交：平滑关闭。
      await _sendBackGesture(tester, 'startBackGesture', progress: 0.6);
      await _sendBackGesture(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsNothing);
    });
  });

  group('帖子回复、评论回复与楼中楼回复全链路', () {
    testWidgets('帖子页底栏回复与楼层评论回复均弹出半屏，支持草稿恢复与表情插入', (tester) async {
      const size = Size(412, 915);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final env = await _createEnv();
      await tester.pumpWidget(
        _buildHost(
          env,
          size: size,
          home: const ThreadPage(threadId: 888, forumId: 7, forumName: '测试'),
        ),
      );
      await tester.pumpAndSettle();

      // 1. 点底栏「发言」弹出帖子回复半屏。
      await tester.tap(find.text('发言'));
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsOneWidget);
      expect(find.text('回复帖子'), findsOneWidget);

      // 输入文字并关闭，验证草稿自动落库。
      await tester.enterText(
        find.byKey(const ValueKey('reply-sheet-input')),
        '先写一半草稿',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reply-sheet-close')));
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsNothing);

      // 重新打开，草稿恢复。
      await tester.tap(find.text('发言'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('reply-sheet-input')),
      );
      expect(field.controller!.text, '先写一半草稿');

      // 展开表情面板并插入一个表情。
      expect(
        find.byKey(const ValueKey('reply-sheet-emoji-panel')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('reply-sheet-emoji-toggle')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('reply-sheet-emoji-panel')),
        findsOneWidget,
      );
      final firstEmojiTap = find
          .descendant(
            of: find.byKey(const ValueKey('reply-sheet-emoji-panel')),
            matching: find.byType(FrostedTapSurface),
          )
          .first;
      await tester.tap(firstEmojiTap);
      await tester.pump();
      expect(
        field.controller!.text,
        contains(TiebaEmoticons.all.first.insertText),
      );

      // 发送成功：收起半屏、草稿清空。
      await tester.tap(find.byKey(const ValueKey('reply-sheet-send')));
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsNothing);
      expect(env.repo.replies.length, 1);
      expect(env.repo.replies.first.quotePostId, isNull);
      expect(env.repo.replies.first.content, startsWith('先写一半草稿'));
      expect(await env.db.getDraft('reply_888_0'), isNull);

      // 2. 点二楼回复按钮：弹出带引用预览的楼层评论回复半屏。
      final post2 = find.byKey(const ValueKey('post-1002'));
      expect(post2, findsOneWidget);
      final replyIcon = find
          .descendant(of: post2, matching: find.byType(FrostedTapSurface))
          .last;
      await tester.tap(replyIcon);
      await tester.pumpAndSettle();

      expect(find.byType(ReplySheet), findsOneWidget);
      expect(find.text('回复 二楼吧友'), findsOneWidget);
      expect(find.text('2楼 · 测试吧'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ReplySheet),
          matching: find.text('这是二楼的评论内容，用来测试引用预览'),
        ),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('reply-sheet-input')),
        '支持二楼',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reply-sheet-send')));
      await tester.pumpAndSettle();

      expect(env.repo.replies.length, 2);
      expect(env.repo.replies.last.quotePostId, 1002);
      expect(env.repo.replies.last.replyUid, 200);
      expect(env.repo.replies.last.content, '支持二楼');
    });

    testWidgets('楼中楼页底栏与点按评论均弹出半屏，并自动补齐楼中楼回复前缀', (tester) async {
      const size = Size(412, 915);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final env = await _createEnv();
      await tester.pumpWidget(
        _buildHost(
          env,
          size: size,
          home: const SubPostsPage(
            threadId: 888,
            postId: 1002,
            forumId: 7,
            forumName: '测试',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. 点底部胶囊条回复该楼层。
      await tester.tap(find.byKey(const ValueKey('subposts-reply-bar')));
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsOneWidget);
      expect(find.text('回复 二楼吧友'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('reply-sheet-input')),
        '顶一下这层',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reply-sheet-send')));
      await tester.pumpAndSettle();

      expect(env.repo.replies.length, 1);
      expect(env.repo.replies.first.quotePostId, 1002);
      expect(env.repo.replies.first.subPostId, isNull);
      expect(env.repo.replies.first.content, '顶一下这层');

      // 2. 直接点楼中楼里的「路人甲」评论：弹出回复路人甲半屏，提交自动带前缀。
      await tester.tap(find.text('路人甲的楼中楼回复'));
      await tester.pumpAndSettle();
      expect(find.byType(ReplySheet), findsOneWidget);
      expect(find.text('回复 路人甲'), findsOneWidget);
      expect(find.text('路人甲的楼中楼回复'), findsNWidgets(2));

      await tester.enterText(
        find.byKey(const ValueKey('reply-sheet-input')),
        '我也觉得',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reply-sheet-send')));
      await tester.pumpAndSettle();

      expect(env.repo.replies.length, 2);
      expect(env.repo.replies.last.quotePostId, 1002);
      expect(env.repo.replies.last.subPostId, 9001);
      expect(env.repo.replies.last.replyUid, 300);
      expect(env.repo.replies.last.content, '回复 路人甲 :我也觉得');
    });
  });
}
