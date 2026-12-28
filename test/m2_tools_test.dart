import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/core/device.dart';
import 'package:tieba_frosted/core/links.dart';
import 'package:tieba_frosted/core/smart_links.dart';
import 'package:tieba_frosted/data/api.dart';
import 'package:tieba_frosted/data/backup_service.dart';
import 'package:tieba_frosted/data/cookie_vault.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/pages/thread_store_page.dart';
import 'package:tieba_frosted/ui/settings_index.dart';
import 'package:tieba_frosted/ui/theme.dart';

Future<
  ({
    SharedPreferences prefs,
    FrostedSettings settings,
    LocalDb db,
    FrostedStore store,
    TiebaRepo repo,
  })
>
_makeEnv([Map<String, Object> seed = const {}]) async {
  SharedPreferences.setMockInitialValues(seed);
  final prefs = await SharedPreferences.getInstance();
  final settings = FrostedSettings(prefs);
  final db = LocalDb.inMemory();
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
  await store.init();
  final dio = Dio();
  final api = TiebaApi(
    dio: dio,
    device: TiebaDevice(
      uuid: '00000000-0000-4000-8000-000000000001',
      androidId: '0123456789abcdef',
      firstInstallTime: 1700000000000,
      lastUpdateTime: 1700000000000,
      activeTimestamp: 1700000000000,
    ),
    credentialProvider: () =>
        (bduss: '', stoken: '', tbs: '', uid: '', zid: '', webCookie: ''),
  );
  final repo = TiebaRepo(
    api: api,
    store: store,
    settings: settings,
    db: db,
    mediaSaver: MediaSaver(dio),
  );
  return (prefs: prefs, settings: settings, db: db, store: store, repo: repo);
}

class _FakeStoreRepo extends TiebaRepo {
  _FakeStoreRepo({
    required super.api,
    required super.store,
    required super.settings,
    required super.db,
    required super.mediaSaver,
    required this.items,
  });

  final List<ThreadStoreItem> items;

  @override
  Future<List<ThreadStoreItem>> getThreadStore({
    int pageSize = 20,
    int offset = 0,
  }) async => items;
}

void main() {
  group('M2 设置关键词搜索', () {
    test('支持中文、别名与拼音首字母匹配', () {
      expect(searchSettingsIndex('hj').any((e) => e.title == '阅读行距'), isTrue);
      expect(searchSettingsIndex('无痕').any((e) => e.title == '无痕浏览模式'), isTrue);
      expect(
        searchSettingsIndex('bf').any((e) => e.title == '数据、缓存与网络'),
        isTrue,
      );
      expect(
        searchSettingsIndex('ip').any((e) => e.title == '隐藏 IP 属地'),
        isTrue,
      );
      expect(searchSettingsIndex('不存在的奇葩词'), isEmpty);
    });
  });

  group('M2 脱敏备份与恢复', () {
    test('导出绝不包含敏感凭据，导入会忽略伪造敏感键并正确恢复数据', () async {
      final env = await _makeEnv({
        'active_account_uid': '999',
        'notice_state_999': '{"secret":"nope"}',
        'dark_mode': 2,
        'store_default_see_lz': true,
      });
      await env.store.saveAccount(
        const AccountRecord(
          uid: '999',
          name: 'secret_user',
          bduss: 'TOP_SECRET_BDUSS',
          stoken: 'TOP_SECRET_STOKEN',
          tbs: 'TOP_SECRET_TBS',
          cookie: 'BDUSS=TOP_SECRET_BDUSS',
        ),
      );
      await env.store.addBlockRule(type: BlockRuleType.keyword, value: '水贴关键词');
      await env.db.setTopForum('flutter', true);
      await env.store.setRemark(uid: 123, remark: '老铁');

      final raw = await BackupService.exportJson(
        prefs: env.prefs,
        db: env.db,
        store: env.store,
      );
      expect(raw.contains('TOP_SECRET_BDUSS'), isFalse);
      expect(raw.contains('TOP_SECRET_STOKEN'), isFalse);
      expect(raw.contains('TOP_SECRET_TBS'), isFalse);
      expect(raw.contains('active_account_uid'), isFalse);
      expect(raw.contains('notice_state'), isFalse);

      // 注入伪造敏感字段后导入到新环境，应被白名单拦截。
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      (decoded['settings'] as Map<String, dynamic>)['bduss'] = 'EVIL';
      (decoded['settings'] as Map<String, dynamic>)['active_account_uid'] = '1';

      final target = await _makeEnv();
      final bundle = BackupService.parseJson(jsonEncode(decoded));
      await BackupService.applyBackup(
        bundle: bundle,
        prefs: target.prefs,
        settings: target.settings,
        db: target.db,
        store: target.store,
        mode: BackupImportMode.overwrite,
        sections: BackupSection.values.toSet(),
      );
      expect(target.prefs.getString('bduss'), isNull);
      expect(target.prefs.getString('active_account_uid'), isNull);
      expect(target.settings.darkMode, 2);
      expect(target.settings.storeDefaultSeeLz, isTrue);
      expect(target.store.blocks.map((e) => e.value), contains('水贴关键词'));
      expect(target.store.topForums, contains('flutter'));
      expect(target.store.remarkFor(123), '老铁');
    });
  });

  group('M2 智能外链与剪贴板贴吧快跳', () {
    test('splitSmartText 识别 http(s) 外链、B站 BV/av 号并避免误判', () {
      final spans = splitSmartText(
        '看这个视频 BV1xx411c7mD 和 av170001，不要误判 java123456，网址 https://example.com/a。',
      );
      expect(
        spans.where((s) => s.kind == SmartLinkKind.bilibili).map((e) => e.url),
        containsAll([
          'https://www.bilibili.com/video/BV1xx411c7mD',
          'https://www.bilibili.com/video/av170001',
        ]),
      );
      expect(
        spans.where((s) => s.kind == SmartLinkKind.url).map((e) => e.url),
        ['https://example.com/a'],
      );
      expect(spans.map((e) => e.text).join(), contains('java123456'));
    });

    test('extractTiebaClipboardLink 提取帖子 / 贴吧 / 忽略普通网页', () {
      final thread = extractTiebaClipboardLink(
        '分享自百度贴吧 https://tieba.baidu.com/p/123456789?pn=1 快来看',
      );
      expect(thread, isNotNull);
      expect(thread!.link, isA<TiebaThreadLink>());
      expect((thread.link as TiebaThreadLink).threadId, 123456789);

      final forum = extractTiebaClipboardLink('tieba://?kw=flutter');
      expect(forum?.link, isA<TiebaForumLink>());

      expect(extractTiebaClipboardLink('https://example.com/news'), isNull);
    });
  });

  group('M2 收藏夹默认值与按吧筛选 UI', () {
    test('storeDefaultSeeLz 默认关闭并可持久化', () async {
      final env = await _makeEnv();
      expect(env.settings.storeDefaultSeeLz, isFalse);
      await env.settings.setStoreDefaultSeeLz(true);
      expect(
        FrostedSettings(
          await SharedPreferences.getInstance(),
        ).storeDefaultSeeLz,
        isTrue,
      );
    });

    testWidgets('ThreadStorePage 按吧筛选生效', (tester) async {
      final env = await _makeEnv();
      final repo = _FakeStoreRepo(
        api: env.repo.api,
        store: env.store,
        settings: env.settings,
        db: env.db,
        mediaSaver: env.repo.mediaSaver,
        items: const [
          ThreadStoreItem(threadId: 1, title: 'Dart 帖子', forumName: 'flutter'),
          ThreadStoreItem(threadId: 2, title: '原神攻略', forumName: 'genshin'),
        ],
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<TiebaRepo>.value(value: repo),
            ChangeNotifierProvider.value(value: env.settings),
            ChangeNotifierProvider.value(value: env.store),
          ],
          child: PrismApp(
            theme: frostedTheme(
              brightness: Brightness.dark,
              accentArgb: defaultAccent.toARGB32(),
              style: env.settings.colorStyle,
            ),
            liquidGlass: null,
            localizationsDelegates: FrostedUiLocalizations.delegates,
            supportedLocales: const [Locale('zh', 'CN')],
            locale: const Locale('zh', 'CN'),
            builder: (context, inner) => ViewScope(
              size: const Size(412, 915),
              isMobile: true,
              child: inner ?? const SizedBox.shrink(),
            ),
            home: const ThreadStorePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Dart 帖子'), findsOneWidget);
      expect(find.text('原神攻略'), findsOneWidget);

      await tester.tap(find.text('flutter吧').first);
      await tester.pumpAndSettle();
      expect(find.text('Dart 帖子'), findsOneWidget);
      expect(find.text('原神攻略'), findsNothing);
    });
  });
}
