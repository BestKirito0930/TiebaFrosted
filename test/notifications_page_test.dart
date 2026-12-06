import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/core/device.dart';
import 'package:tieba_frosted/data/api.dart';
import 'package:tieba_frosted/data/cookie_vault.dart';
import 'package:tieba_frosted/data/im_center.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/notice_center.dart';
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/data/tab_cache.dart';
import 'package:tieba_frosted/ui/chrome.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/pages/notifications_page.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/notice_card.dart';
import 'package:tieba_frosted/ui/widgets/segmented_capsule.dart';
import 'package:tieba_frosted/ui/widgets/swipe_pager.dart';

const _size = Size(412, 915);

/// 按路径回不同的消息列表：默认全空，测试里注入想要的条目。
class _NoticeAdapter implements HttpClientAdapter {
  _NoticeAdapter({this.bodies = const {}});

  /// 路径片段 → 响应体。命中第一条包含的片段即返回。
  final Map<String, String> bodies;

  final List<String> paths = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.path);
    for (final entry in bodies.entries) {
      if (options.path.contains(entry.key)) {
        return ResponseBody.fromString(entry.value, 200);
      }
    }
    if (options.responseType == ResponseType.bytes) {
      return ResponseBody.fromBytes(const [0x12, 0x00], 200);
    }
    return ResponseBody.fromString('{"error_code":"0"}', 200);
  }

  @override
  void close({bool force = false}) {}
}

typedef _Env = ({
  FrostedSettings settings,
  FrostedStore store,
  TiebaRepo repo,
  ImCenter im,
  LocalDb db,
});

Future<_Env> _buildEnv(_NoticeAdapter adapter) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = FrostedSettings(prefs);
  final db = LocalDb.inMemory();
  await db.upsertAccount(
    const AccountRecord(
      uid: '1001',
      name: 'frosted',
      bduss: 'BDUSS_TEST',
      stoken: 'ST_TEST',
      tbs: 'TBS_TEST',
    ),
  );
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
  await store.init();
  final dio = Dio()..httpClientAdapter = adapter;
  final api = TiebaApi(
    device: TiebaDevice.ephemeral(),
    dio: dio,
    credentialProvider: () => (
      bduss: store.bduss,
      stoken: store.stoken,
      tbs: store.tbs,
      uid: store.uid,
      zid: store.zid,
      webCookie: store.webCookie,
    ),
  );
  final repo = TiebaRepo(
    api: api,
    store: store,
    settings: settings,
    db: db,
    mediaSaver: MediaSaver(dio),
  );
  final im = ImCenter(
    repo: repo,
    store: store,
    db: db,
    device: api.device,
    autoConnect: false,
    enableProfileEnrichment: false,
  );
  return (settings: settings, store: store, repo: repo, im: im, db: db);
}

Widget _host({
  required FrostedSettings settings,
  required FrostedStore store,
  required TiebaRepo repo,
  required ImCenter im,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<FrostedSettings>.value(value: settings),
      ChangeNotifierProvider<FrostedStore>.value(value: store),
      ChangeNotifierProvider<ImCenter>.value(value: im),
      Provider<TiebaRepo>.value(value: repo),
      ChangeNotifierProvider<NoticeCenter>(
        create: (_) =>
            NoticeCenter(repo: repo, settings: settings, store: store),
      ),
      ChangeNotifierProvider<ChromeController>(
        create: (_) => ChromeController(),
      ),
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
        home: const NotificationsPage(),
      ),
    ),
  );
}

String _noticeJson({
  required int postId,
  required int time,
  required String name,
  int userId = 0,
  String listKey = 'reply_list',
  String actorKey = 'replyer',
}) {
  // 真实响应里「列表名」与「操作人键」是两层：列表叫 reply_list / at_list /
  // agree_list，操作人放在 replyer / agree_user 里。
  final actor = '{"id":"$userId","name":"$name"}';
  return '{"error_code":"0",'
      '"$listKey":[{"post_id":"$postId","thread_id":"${9000 + postId}",'
      '"title":"帖子 $postId","content":"内容 $postId",'
      '"fname":"frosted","time":"$time","$actorKey":$actor}],'
      '"page":{"has_more":"0"}}';
}

void main() {
  setUp(() {
    TabSnapshotCache.instance.configureForTesting(() async => null);
  });
  tearDown(() {
    TabSnapshotCache.instance.configureForTesting(null);
  });

  testWidgets('消息页四段：回复我 / 赞我 / @提到 / 私信，点赞单独成栏', (tester) async {
    final adapter = _NoticeAdapter(
      bodies: {
        'replyme': _noticeJson(postId: 11, time: 100, name: '回复我的人'),
        'agreeme': _noticeJson(
          postId: 22,
          time: 200,
          name: '点赞我的人',
          userId: 7,
          listKey: 'agree_list',
          actorKey: 'agree_user',
        ),
        'atme': _noticeJson(
          postId: 33,
          time: 300,
          name: '@我的人',
          listKey: 'at_list',
        ),
      },
    );
    final env = await _buildEnv(adapter);
    await tester.pumpWidget(
      _host(
        settings: env.settings,
        store: env.store,
        repo: env.repo,
        im: env.im,
      ),
    );
    await tester.pumpAndSettle();

    // 默认停在「回复我」，只拉回复。
    expect(find.byType(NoticeCard), findsOneWidget);
    expect(
      tester.widget<NoticeCard>(find.byType(NoticeCard)).item.userName,
      '回复我的人',
    );
    expect(adapter.paths.where((p) => p.contains('agreeme')), isEmpty);

    // 切到「赞我」：走 /c/u/feed/agreeme，卡片带点赞文案与图标。
    await tester.tap(find.text('赞我'));
    await tester.pumpAndSettle();
    expect(adapter.paths.any((p) => p.contains('agreeme')), isTrue);
    final like = tester.widget<NoticeCard>(find.byType(NoticeCard));
    expect(like.item.userName, '点赞我的人');
    expect(like.kind, NoticeKind.like);
    expect(like.action, '赞了你的帖子');

    // 再切到「@提到」：三栏各自保活，切回来不重复请求。
    await tester.tap(find.text('@提到'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NoticeCard>(find.byType(NoticeCard)).item.userName,
      '@我的人',
    );
    final likeCalls = adapter.paths.where((p) => p.contains('agreeme')).length;
    await tester.tap(find.text('赞我'));
    await tester.pumpAndSettle();
    expect(
      adapter.paths.where((p) => p.contains('agreeme')).length,
      likeCalls,
      reason: '切回已加载的分栏不该重新请求',
    );

    // 第四段是私信。
    expect(find.textContaining('私信'), findsWidgets);
  });

  testWidgets('点赞分栏为空时给专门的空态', (tester) async {
    final adapter = _NoticeAdapter();
    final env = await _buildEnv(adapter);
    await tester.pumpWidget(
      _host(
        settings: env.settings,
        store: env.store,
        repo: env.repo,
        im: env.im,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('赞我'));
    await tester.pumpAndSettle();
    expect(find.text('还没有人赞过你'), findsOneWidget);
    expect(find.byType(NoticeCard), findsNothing);
  });

  testWidgets('底栏双击刷新时，点赞分栏也走 agreeme', (tester) async {
    final adapter = _NoticeAdapter();
    final env = await _buildEnv(adapter);
    await tester.pumpWidget(
      _host(
        settings: env.settings,
        store: env.store,
        repo: env.repo,
        im: env.im,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('赞我'));
    await tester.pumpAndSettle();
    adapter.paths.clear();

    // 模拟底栏双击「消息」：与 ChromeController.requestNotificationsRefresh 等价。
    final chrome = tester
        .element(find.byType(NotificationsPage))
        .read<ChromeController>();
    chrome.requestNotificationsRefresh();
    await tester.pumpAndSettle();

    expect(adapter.paths.any((p) => p.contains('agreeme')), isTrue);
  });

  testWidgets('左右滑动也能切换四个分栏', (tester) async {
    final adapter = _NoticeAdapter(
      bodies: {
        'replyme': _noticeJson(postId: 11, time: 100, name: '回复我的人'),
        'agreeme': _noticeJson(
          postId: 22,
          time: 200,
          name: '点赞我的人',
          userId: 7,
          listKey: 'agree_list',
          actorKey: 'agree_user',
        ),
        'atme': _noticeJson(
          postId: 33,
          time: 300,
          name: '@我的人',
          listKey: 'at_list',
        ),
      },
    );
    final env = await _buildEnv(adapter);
    await tester.pumpWidget(
      _host(
        settings: env.settings,
        store: env.store,
        repo: env.repo,
        im: env.im,
      ),
    );
    await tester.pumpAndSettle();

    int swipeValue() => tester
        .widget<FrostedSegmentedControl<int>>(
          find.byType(FrostedSegmentedControl<int>),
        )
        .value;

    expect(swipeValue(), 0);

    // 向左滑（内容向前翻）→ 赞我
    await tester.drag(find.byType(SwipePager), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(swipeValue(), 1);
    expect(
      tester.widget<NoticeCard>(find.byType(NoticeCard)).item.userName,
      '点赞我的人',
    );

    // 再滑一次 → @提到
    await tester.drag(find.byType(SwipePager), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(swipeValue(), 2);

    // 向右滑回 → 赞我
    await tester.drag(find.byType(SwipePager), const Offset(260, 0));
    await tester.pumpAndSettle();
    expect(swipeValue(), 1);

    // 最左侧再往右滑不会越过第一栏
    await tester.drag(find.byType(SwipePager), const Offset(260, 0));
    await tester.pumpAndSettle();
    expect(swipeValue(), 0);
    await tester.drag(find.byType(SwipePager), const Offset(260, 0));
    await tester.pumpAndSettle();
    expect(swipeValue(), 0, reason: '第一栏不该再往右翻');
  });

  testWidgets('点赞条目只有 uid 时不报错，postId/threadId 也不被 uid 顶掉', (tester) async {
    // agreeme 只给 uid 与帖子 id，其余全缺——真机就是这个形态。
    // 补资料走的是 protobuf 的用户资料接口，widget 测试里不构造那份二进制，
    // 这里只断言「缺字段不会崩、id 不会串」，补全链路由单测覆盖。
    final adapter = _NoticeAdapter(
      bodies: {
        'agreeme':
            '{"error_code":"0","agree_list":[{"post_id":"22",'
            '"thread_id":"9022","user_id":"7","time":"200"}],'
            '"page":{"has_more":"0"}}',
      },
    );
    final env = await _buildEnv(adapter);
    await tester.pumpWidget(
      _host(
        settings: env.settings,
        store: env.store,
        repo: env.repo,
        im: env.im,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('赞我'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final card = tester.widget<NoticeCard>(find.byType(NoticeCard));
    expect(card.item.postId, 22);
    expect(card.item.threadId, 9022);
    expect(card.item.userId, 7);
    // 名字拿不到就退化成占位，不能让卡片空着。
    expect(find.text('贴吧用户'), findsOneWidget);
  });
}

