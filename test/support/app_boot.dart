import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' show Theme;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/app.dart';
import 'package:tieba_frosted/core/device.dart';
import 'package:tieba_frosted/data/api.dart';
import 'package:tieba_frosted/data/cookie_vault.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/data/updater.dart';

export 'package:tieba_frosted/data/settings.dart';

/// 以手机形态（412×915，短边 < 600）启动一次完整的应用，返回它的设置。
///
/// 画布默认 800×600 的短边正好 600，会按平板渲染成只带图标的侧栏；主题与滚动
/// 相关的断言都按手机形态写，所以这里钉死尺寸。[size] 只是逻辑尺寸（dpr 固定
/// 为 1），要验平板形态就传 1097×617 这种短边 ≥ 600 的尺寸。
///
/// [launches] 模拟进程入口已经跑过几次 `registerLaunch()`：默认 0 次，也就是
/// 「启动计数没动过」的老启动态，既有用例因此完全不受「求 Star」页影响。
Future<FrostedSettings> bootFrostedApp(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  Size size = const Size(412, 915),
  int launches = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'v2_welcome_shown': true, ...prefs});
  final sp = await SharedPreferences.getInstance();
  final settings = FrostedSettings(sp);
  for (var i = 0; i < launches; i++) {
    settings.registerLaunch();
  }
  final db = LocalDb.inMemory();
  final cookies = CookieVault();
  final store = FrostedStore(db: db, prefs: sp, cookies: cookies);
  await store.init();
  final dio = Dio()..httpClientAdapter = _EmptyAdapter();
  final api = TiebaApi(
    device: TiebaDevice.ephemeral(),
    dio: dio,
    credentialProvider: () =>
        (bduss: '', stoken: '', tbs: '', uid: '', zid: '', webCookie: ''),
  );
  final mediaSaver = MediaSaver(api.rawDio);
  final repo = TiebaRepo(
    api: api,
    store: store,
    settings: settings,
    db: db,
    mediaSaver: mediaSaver,
  );

  await tester.pumpWidget(
    TiebaFrostedApp(
      settings: settings,
      store: store,
      db: db,
      mediaSaver: mediaSaver,
      repo: repo,
      updater: FrostedUpdater(sp),
    ),
  );
  await tester.pumpAndSettle();
  return settings;
}

/// 读出某个部件此刻拿到的主题主色（主题换了，它就该变）。
Color primaryOf(WidgetTester tester, Finder finder) =>
    Theme.of(tester.element(finder)).colorScheme.primary;

class _EmptyAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(const [0x12, 0x00], 200);

  @override
  void close({bool force = false}) {}
}
