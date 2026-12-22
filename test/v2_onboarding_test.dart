import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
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
import 'package:tieba_frosted/ui/pages/onboarding_page.dart';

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

Future<FrostedSettings> _pumpOnboarding(
  WidgetTester tester, {
  Size size = const Size(412, 915),
  Map<String, Object> initialPrefs = const {},
  bool loggedIn = false,
}) async {
  SharedPreferences.setMockInitialValues(initialPrefs);
  final prefs = await SharedPreferences.getInstance();
  final settings = FrostedSettings(prefs);
  final db = LocalDb.inMemory();
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
  if (loggedIn) {
    await db.upsertAccount(
      const AccountRecord(
        uid: '3001',
        name: 'user',
        nameShow: '老用户',
        bduss: 'BDUSS_OK',
        stoken: 'ST_OK',
      ),
    );
  }
  await store.init();
  final dio = Dio()..httpClientAdapter = _EmptyAdapter();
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
  final mediaSaver = MediaSaver(api.rawDio);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    TiebaFrostedApp(
      key: ValueKey('onboarding-${size.width}x${size.height}-$loggedIn-${initialPrefs.hashCode}'),
      settings: settings,
      store: store,
      db: db,
      mediaSaver: mediaSaver,
      repo: TiebaRepo(
        api: api,
        store: store,
        settings: settings,
        db: db,
        mediaSaver: mediaSaver,
      ),
      updater: FrostedUpdater(prefs),
    ),
  );
  await tester.pumpAndSettle();
  return settings;
}

void main() {
  testWidgets('新装与含 1.x 旧键升级均进入统一 4 屏欢迎页', (tester) async {
    await _pumpOnboarding(
      tester,
      initialPrefs: {'color_style': ColorStyle.vivid.index, 'dark_mode': 1},
    );
    expect(find.byType(OnboardingPage), findsOneWidget);
    expect(find.text('欢迎来到 TiebaFrosted 2.0'), findsOneWidget);
  });

  testWidgets('第 2 屏直选 Material 3 Expressive 即时生效并持久化', (tester) async {
    final settings = await _pumpOnboarding(tester);
    await tester.tap(find.text('开始探索 2.0'));
    await tester.pumpAndSettle();

    expect(find.text('选择你喜欢的设计语言'), findsOneWidget);
    await tester.tap(find.text('Material 3 Expressive'));
    await tester.pumpAndSettle();
    expect(settings.uiStyle, UiStyle.material3);

    // 走到第 4 屏并进入主壳
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('先登录账号再进入'), findsOneWidget);
    await tester.tap(find.text('进入 TiebaFrosted 2.0'));
    await tester.pumpAndSettle();
    expect(settings.v2WelcomeShown, isTrue);
    expect(find.byType(OnboardingPage), findsNothing);
    expect(find.byType(AdaptiveShellScaffold), findsOneWidget);
  });

  testWidgets('点击跳过严格保留默认 Prism 并标记不再弹出', (tester) async {
    final settings = await _pumpOnboarding(tester);
    await tester.tap(find.text('开始探索 2.0'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Material 3 Expressive'));
    await tester.pumpAndSettle();
    expect(settings.uiStyle, UiStyle.material3);

    await tester.tap(find.text('跳过'));
    await tester.pumpAndSettle();
    expect(settings.uiStyle, UiStyle.prism);
    expect(settings.v2WelcomeShown, isTrue);
    expect(find.byType(OnboardingPage), findsNothing);
  });

  testWidgets('已登录态第 4 屏隐藏先登录账号再进入按钮', (tester) async {
    await _pumpOnboarding(tester, loggedIn: true);
    await tester.tap(find.text('开始探索 2.0'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
    expect(find.text('先登录账号再进入'), findsNothing);
    expect(find.text('进入 TiebaFrosted 2.0'), findsOneWidget);
  });

  testWidgets('四个标准视口下零 RenderFlex overflow', (tester) async {
    for (final viewport in const [
      Size(412, 915),
      Size(915, 412),
      Size(800, 1280),
      Size(1280, 800),
    ]) {
      await _pumpOnboarding(tester, size: viewport);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('开始探索 2.0'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
