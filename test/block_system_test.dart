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
import 'package:tieba_frosted/ui/pages/settings_block_page.dart';
import 'package:tieba_frosted/ui/theme.dart';

Future<({FrostedSettings settings, FrostedStore store, TiebaRepo repo})>
_makeEnv() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = FrostedSettings(prefs);
  final db = LocalDb.inMemory();
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
  await store.init();
  final device = TiebaDevice(
    uuid: 'test-uuid',
    androidId: '0123456789abcdef',
    firstInstallTime: 1700000000000,
    lastUpdateTime: 1700000000000,
    activeTimestamp: 1700000000000,
  );
  final api = TiebaApi(
    device: device,
    credentialProvider: () => (
      bduss: '',
      stoken: '',
      tbs: '',
      uid: '',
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
  return (settings: settings, store: store, repo: repo);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('屏蔽系统（UID / 白名单 / 楼层正文 / 楼中楼）', () {
    test('按 UID 屏蔽用户在对方改昵称后仍生效，且保留昵称别名', () async {
      final env = await _makeEnv();
      await env.store.blockUser(uid: 889900, displayName: '旧昵称');
      expect(env.store.blocks.length, equals(1));
      expect(env.store.blocks.first.value, equals('889900'));
      expect(env.store.blocks.first.label, equals('旧昵称'));

      expect(
        env.store.shouldBlock(userUid: '889900', userName: '换了新昵称'),
        isTrue,
      );
      expect(
        env.store.shouldBlock(userUid: '112233', userName: '旧昵称'),
        isFalse,
      );
    });

    test('filterPosts 过滤楼层正文关键词、嵌套楼中楼，且白名单优先放行', () async {
      final env = await _makeEnv();
      await env.store.addBlockRule(
        type: BlockRuleType.keyword,
        value: '广告',
      );
      await env.store.addBlockRule(
        type: BlockRuleType.user,
        value: '777',
        label: '信任楼主',
        isWhitelist: true,
      );

      const posts = [
        TiebaPost(
          id: 1,
          floor: 2,
          author: TiebaUser(id: 100, nameShow: '路人甲'),
          content: [RichTextNode('这是一条广告推销')],
        ),
        TiebaPost(
          id: 2,
          floor: 3,
          author: TiebaUser(id: 777, nameShow: '信任楼主'),
          content: [RichTextNode('虽然提到广告但在白名单')],
        ),
        TiebaPost(
          id: 3,
          floor: 4,
          author: TiebaUser(id: 200, nameShow: '正常楼层'),
          content: [RichTextNode('正常讨论')],
          subPosts: [
            TiebaSubPost(
              id: 31,
              author: TiebaUser(id: 300, nameShow: '小广告'),
              content: [RichTextNode('点我广告链接')],
            ),
            TiebaSubPost(
              id: 32,
              author: TiebaUser(id: 301, nameShow: '热心网友'),
              content: [RichTextNode('赞同楼上')],
            ),
          ],
        ),
      ];

      final filtered = env.repo.filterPosts(posts);
      expect(filtered.map((p) => p.id).toList(), equals([2, 3]));
      expect(filtered.last.subPosts.map((s) => s.id).toList(), equals([32]));
    });

    test('updateBlockRule 支持在黑名单与白名单之间切换', () async {
      final env = await _makeEnv();
      await env.store.addBlockRule(
        type: BlockRuleType.keyword,
        value: '剧透',
      );
      final rule = env.store.blocks.first;
      expect(env.store.shouldBlock(text: '大结局剧透'), isTrue);

      await env.store.updateBlockRule(rule.copyWith(isWhitelist: true));
      expect(env.store.blocks.first.isWhitelist, isTrue);
      expect(env.store.shouldBlock(text: '大结局剧透'), isFalse);
    });

    testWidgets('SettingsBlockPage 支持展示并筛选黑名单与白名单规则', (tester) async {
      final env = await _makeEnv();
      await env.store.addBlockRule(
        type: BlockRuleType.keyword,
        value: '水帖',
      );
      await env.store.blockUser(
        uid: 42,
        displayName: '好友A',
        isWhitelist: true,
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: env.settings),
            ChangeNotifierProvider.value(value: env.store),
          ],
          child: PrismApp(
            theme: frostedTheme(
              brightness: Brightness.light,
              accentArgb: defaultAccent.toARGB32(),
            ),
            darkTheme: frostedTheme(
              brightness: Brightness.dark,
              accentArgb: defaultAccent.toARGB32(),
            ),
            builder: (context, child) => ViewScope(
              size: MediaQuery.sizeOf(context),
              isMobile: true,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const SettingsBlockPage(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('水帖'), findsOneWidget);
      expect(find.text('好友A'), findsOneWidget);
      expect(find.text('UID 42'), findsOneWidget);

      await tester.tap(find.text('白名单'));
      await tester.pump();
      expect(find.text('好友A'), findsOneWidget);
      expect(find.text('水帖'), findsNothing);
    });
  });
}
