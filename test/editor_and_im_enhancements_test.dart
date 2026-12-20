import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tieba_frosted/core/device.dart';
import 'package:tieba_frosted/core/emoticons.dart';
import 'package:tieba_frosted/data/api.dart';
import 'package:tieba_frosted/data/cookie_vault.dart';
import 'package:tieba_frosted/data/im_center.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/at_mention_picker.dart';
import 'package:tieba_frosted/ui/widgets/emoji_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('扩展表情与最近常用表情面板', () {
    test('扩展表情注册与 byName 解析正常', () {
      expect(TiebaEmoticons.idForName('噗'), equals('image_emoticon89'));
      expect(TiebaEmoticons.idForName('摊手'), equals('image_emoticon93'));
      expect(TiebaEmoticons.byName('突然兴奋')?.id, equals('image_emoticon97'));
    });

    test('recordRecentEmoticon 按最近使用置顶去重并封顶 16 个', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = FrostedSettings(prefs);

      for (var i = 0; i < 20; i++) {
        await settings.recordRecentEmoticon('emo_$i');
      }
      expect(settings.recentEmoticons.length, equals(16));
      expect(settings.recentEmoticons.first, equals('emo_19'));

      await settings.recordRecentEmoticon('emo_10');
      expect(settings.recentEmoticons.first, equals('emo_10'));
      expect(
        settings.recentEmoticons.where((e) => e == 'emo_10').length,
        equals(1),
      );
    });

    testWidgets('TiebaEmojiPanel 有常用记录时显示「最近常用」区块并回调选中表情', (tester) async {
      SharedPreferences.setMockInitialValues({
        'recent_emoticons': ['滑稽', '吃瓜'],
      });
      final prefs = await SharedPreferences.getInstance();
      final settings = FrostedSettings(prefs);
      TiebaEmoticon? picked;

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: settings,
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
            home: Align(
              alignment: Alignment.bottomCenter,
              child: TiebaEmojiPanel(
                height: 220,
                onSelect: (e) => picked = e,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('最近常用'), findsOneWidget);
      expect(find.text('全部表情'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('滑稽').first);
      await tester.pump();
      expect(picked?.name, equals('滑稽'));
    });
  });

  group('@提及选人弹窗', () {
    testWidgets('展示候选吧友并在点击后返回用户名', (tester) async {
      String? chosen;
      await tester.pumpWidget(
        PrismApp(
          theme: frostedTheme(
            brightness: Brightness.light,
            accentArgb: defaultAccent.toARGB32(),
          ),
          darkTheme: frostedTheme(
            brightness: Brightness.dark,
            accentArgb: defaultAccent.toARGB32(),
          ),
          localizationsDelegates: FrostedUiLocalizations.delegates,
          supportedLocales: const [Locale('zh', 'CN')],
          locale: const Locale('zh', 'CN'),
          builder: (context, child) => ViewScope(
            size: MediaQuery.sizeOf(context),
            isMobile: true,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async {
                  chosen = await showAtMentionPicker(
                    context,
                    candidates: const [
                      TiebaUser(id: 1, name: 'zhangsan', nameShow: '张三'),
                      TiebaUser(id: 2, name: 'lisi', nameShow: '李四'),
                    ],
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();

      expect(find.text('张三'), findsOneWidget);
      expect(find.text('李四'), findsOneWidget);

      await tester.tap(find.text('张三'));
      await tester.pumpAndSettle();
      expect(chosen, equals('zhangsan'));
    });
  });

  group('私信本地记录搜索与单会话免打扰', () {
    test('LocalDb.searchImMessages 仅命中当前会话文本消息', () async {
      final db = LocalDb.inMemory();
      await db.insertImMessage(
        const ImMessageRecord(
          accountUid: 'u1',
          peerUid: 200,
          isMine: false,
          content: '明天一起吃火锅吗',
          createTime: 1000,
        ),
      );
      await db.insertImMessage(
        const ImMessageRecord(
          accountUid: 'u1',
          peerUid: 200,
          isMine: true,
          content: '好呀，晚上七点',
          createTime: 1010,
        ),
      );
      await db.insertImMessage(
        const ImMessageRecord(
          accountUid: 'u1',
          peerUid: 300,
          isMine: false,
          content: '别的会话里的火锅',
          createTime: 1020,
        ),
      );

      final hits = await db.searchImMessages('u1', 200, '火锅');
      expect(hits.length, equals(1));
      expect(hits.first.content, equals('明天一起吃火锅吗'));
    });

    test('ImCenter.setMuted 持久化会话免打扰状态', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = FrostedSettings(prefs);
      final db = LocalDb.inMemory();
      final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
      await store.init();
      await store.saveAccount(
        const AccountRecord(
          uid: '100',
          name: 'me',
          bduss: 'bduss_x',
          stoken: 'st_x',
          tbs: 'tbs_x',
        ),
      );
      final device = TiebaDevice(
        uuid: 'u',
        androidId: '0123456789abcdef',
        firstInstallTime: 1700000000000,
        lastUpdateTime: 1700000000000,
        activeTimestamp: 1700000000000,
      );
      final api = TiebaApi(
        device: device,
        credentialProvider: () => (
          bduss: store.bduss,
          stoken: store.stoken,
          tbs: store.tbs,
          uid: store.uid,
          zid: store.zid,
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
      final im = ImCenter(
        repo: repo,
        store: store,
        db: db,
        device: device,
        autoConnect: false,
        enableProfileEnrichment: false,
      );
      addTearDown(im.dispose);

      await im.openOrCreateConversation(peerUid: 555, peerNameShow: '好友');
      expect(im.conversationOf(555)?.muted, isFalse);

      await im.setMuted(555, true);
      expect(im.conversationOf(555)?.muted, isTrue);

      await im.setMuted(555, false);
      expect(im.conversationOf(555)?.muted, isFalse);
    });
  });
}
