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
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/pages/user_profile_page.dart';
import 'package:tieba_frosted/ui/pages/web_page.dart';
import 'package:tieba_frosted/ui/routes.dart';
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

Future<Widget> _buildProfileHost({
  int uid = 42,
  String name = '吧友甲',
  String? activeUid,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = FrostedSettings(prefs);
  final db = LocalDb.inMemory();
  final cookies = CookieVault();
  final store = FrostedStore(db: db, prefs: prefs, cookies: cookies);
  await store.init();
  if (activeUid != null) {
    // 直接写库再 init：saveAccount 会顺手把 Cookie 推进 WebView，测试环境
    // 没有原生通道，那条 await 在 FakeAsync 里等不到回调。
    await db.upsertAccount(
      AccountRecord(
        uid: activeUid,
        name: '本人',
        bduss: 'bduss-for-test',
        updatedAt: 1,
      ),
    );
    await store.init();
  }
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
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<FrostedSettings>.value(value: settings),
      ChangeNotifierProvider<FrostedStore>.value(value: store),
      Provider<LocalDb>.value(value: db),
      Provider<TiebaRepo>.value(value: repo),
    ],
    child: _prism(
      settings,
      UserProfilePage(uid: uid, initialName: name),
    ),
  );
}

void main() {
  group('私信地址', () {
    test('不带 uid 时落在私信中心', () {
      expect(
        privateMessageUrl(),
        'https://tieba.baidu.com/im/pcmsg',
      );
    });

    test('带 uid 时拼上 uid 参数，网页端认它就直接进会话', () {
      expect(
        privateMessageUrl(uid: 42),
        'https://tieba.baidu.com/im/pcmsg?uid=42',
      );
      expect(privateMessageUrl(uid: 0), privateMessageUrl());
    });
  });

  testWidgets('他人主页有「私信」按钮，未登录时先引导登录而不是直接开网页', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(await _buildProfileHost());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('私信'), findsOneWidget);

    await tester.tap(find.text('私信'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('私信需要贴吧账号登录后才能收发'), findsOneWidget);
    expect(find.byType(WebPage), findsNothing, reason: '未登录不该直接打开网页');
  });

  testWidgets('自己的主页不显示「私信」', (tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      await _buildProfileHost(uid: 42, name: '本人', activeUid: '42'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('私信'), findsNothing);
  });
}
