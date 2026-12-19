import 'package:flutter/material.dart' as material;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/routes.dart';
import 'package:tieba_frosted/ui/widgets/thread_card.dart';

import 'support/app_boot.dart';

Future<FrostedSettings> _settings([
  Map<String, Object> prefs = const {},
]) async {
  SharedPreferences.setMockInitialValues(prefs);
  return FrostedSettings(await SharedPreferences.getInstance());
}

final int _twoHoursAgo =
    DateTime.now().subtract(const Duration(hours: 2)).millisecondsSinceEpoch ~/
    1000;

TiebaThread _thread({
  String forumName = '谷歌gemini',
  String forumAvatar = 'https://tieba.baidu.com/forum_avatar/gemini.jpg',
  String nameShow = 'Gemini酱',
  String name = 'gemini_fan',
  String ip = '浙江',
  int tabId = 0,
  String tabName = '',
}) => TiebaThread(
  id: 1,
  threadId: 1,
  title: '千万不要让Gemini给你打分！',
  abstractText: '外网有个老哥跑去让 Gemini 4 Neon 翻旧账评价自己的智力水平。',
  forumName: forumName,
  forumAvatar: forumAvatar,
  tabId: tabId,
  tabName: tabName,
  createTime: _twoHoursAgo,
  replyNum: 17,
  viewNum: 5784,
  author: TiebaUser(
    id: 42,
    name: name,
    nameShow: nameShow,
    portrait: '',
    levelId: 6,
    ipAddress: ip,
  ),
);

Future<void> _pumpCard(
  WidgetTester tester, {
  required FrostedSettings settings,
  required TiebaThread thread,
  bool showForumBadge = true,
  Size size = const Size(412, 915),
  VoidCallback? onAuthorTap,
  VoidCallback? onForumTap,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<FrostedSettings>.value(
      value: settings,
      child: material.MaterialApp(
        localizationsDelegates: FrostedUiLocalizations.delegates,
        supportedLocales: const [Locale('en', 'US')],
        locale: const Locale('en', 'US'),
        home: material.Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: ThreadCard(
              thread: thread,
              showForumBadge: showForumBadge,
              onAuthorTap: onAuthorTap,
              onForumTap: onForumTap,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('信息流卡片头部', () {
    testWidgets('默认：左上用户名、右上吧名胶囊，点哪边进哪边', (tester) async {
      var authorTaps = 0;
      var forumTaps = 0;
      await _pumpCard(
        tester,
        settings: await _settings(),
        thread: _thread(),
        onAuthorTap: () => authorTaps++,
        onForumTap: () => forumTaps++,
      );

      final name = find.text('Gemini酱');
      final forum = find.text('谷歌gemini吧');
      expect(name, findsOneWidget);
      expect(forum, findsOneWidget);
      expect(
        tester.getRect(name).left,
        lessThan(tester.getRect(forum).left),
        reason: '用户名在左，吧名胶囊在右',
      );

      await tester.tap(name);
      await tester.pumpAndSettle();
      expect(authorTaps, 1, reason: '左上那块进用户主页');
      expect(forumTaps, 0);

      await tester.tap(forum);
      await tester.pumpAndSettle();
      expect(forumTaps, 1, reason: '右上胶囊进贴吧');
      expect(authorTaps, 1);
    });

    testWidgets('开关打开：左上吧名、右上用户名胶囊，点击目标跟着换', (tester) async {
      var authorTaps = 0;
      var forumTaps = 0;
      await _pumpCard(
        tester,
        settings: await _settings({'card_header_forum_first': true}),
        thread: _thread(),
        onAuthorTap: () => authorTaps++,
        onForumTap: () => forumTaps++,
      );

      final forum = find.text('谷歌gemini吧');
      final name = find.text('Gemini酱');
      expect(forum, findsOneWidget);
      expect(name, findsOneWidget);
      expect(
        tester.getRect(forum).left,
        lessThan(tester.getRect(name).left),
        reason: '吧名换到左上，用户名收进右侧胶囊',
      );
      // 胶囊确实贴在右边，且等级徽章装在胶囊里，不是散在卡片上。
      final pill = tester.getRect(
        find.byKey(const ValueKey('thread-card-user-pill')),
      );
      expect(pill.left, greaterThan(tester.getRect(forum).right));
      expect(pill.right, lessThanOrEqualTo(412));
      expect(pill.contains(tester.getRect(find.text('Lv.6')).center), isTrue);
      // 吧名那块还带着时间。
      expect(find.textContaining('2小时前'), findsOneWidget);
      expect(find.text('Lv.6'), findsOneWidget);

      await tester.tap(forum);
      await tester.pumpAndSettle();
      expect(forumTaps, 1, reason: '左上那块进贴吧');
      expect(authorTaps, 0);

      await tester.tap(name);
      await tester.pumpAndSettle();
      expect(authorTaps, 1, reason: '右上胶囊进用户主页');
      expect(forumTaps, 1);
    });

    testWidgets('胶囊里同时显示用户名与昵称时带上 @ID', (tester) async {
      await _pumpCard(
        tester,
        settings: await _settings({
          'card_header_forum_first': true,
          'show_both_username_and_nickname': true,
        }),
        thread: _thread(),
      );

      expect(
        find.textContaining('@gemini_fan', findRichText: true),
        findsOneWidget,
        reason: '昵称搬进胶囊后，@用户名跟着搬过去',
      );
      expect(find.textContaining('浙江'), findsOneWidget);
    });

    testWidgets('吧页（不挂吧名胶囊）即使开关打开也保持用户名在左', (tester) async {
      await _pumpCard(
        tester,
        settings: await _settings({'card_header_forum_first': true}),
        thread: _thread(),
        showForumBadge: false,
      );

      final name = find.text('Gemini酱');
      expect(name, findsOneWidget);
      expect(tester.getRect(name).left, lessThan(200), reason: '仍在左上');
      expect(find.text('谷歌gemini吧'), findsNothing);
    });

    testWidgets('吧页帖子右上角胶囊显示所属分区，不重复显示吧名', (tester) async {
      await _pumpCard(
        tester,
        settings: await _settings({'card_header_forum_first': true}),
        thread: _thread(tabId: 101, tabName: '吧友互助'),
        showForumBadge: false,
      );

      final name = find.text('Gemini酱');
      final tab = find.text('吧友互助');
      expect(name, findsOneWidget);
      expect(tab, findsOneWidget);
      expect(find.text('谷歌gemini吧'), findsNothing);
      expect(find.byKey(const ValueKey('thread-card-forum-pill')), findsNothing);
      final pill = tester.getRect(
        find.byKey(const ValueKey('thread-card-tab-pill')),
      );
      expect(tester.getRect(name).left, lessThan(pill.left));
      expect(pill.right, lessThanOrEqualTo(412));
    });

    testWidgets('吧页帖子没有分区时不显示右上胶囊', (tester) async {
      await _pumpCard(
        tester,
        settings: await _settings(),
        thread: _thread(),
        showForumBadge: false,
      );

      expect(find.byKey(const ValueKey('thread-card-tab-pill')), findsNothing);
      expect(find.byKey(const ValueKey('thread-card-forum-pill')), findsNothing);
    });

    testWidgets('普通信息流仍显示吧名胶囊，不会把分区顶到右上角', (tester) async {
      await _pumpCard(
        tester,
        settings: await _settings(),
        thread: _thread(tabId: 101, tabName: '吧友互助'),
      );

      expect(find.text('谷歌gemini吧'), findsOneWidget);
      expect(find.byKey(const ValueKey('thread-card-forum-pill')), findsOneWidget);
      expect(find.byKey(const ValueKey('thread-card-tab-pill')), findsNothing);
      expect(find.text('吧友互助'), findsNothing);
    });

    testWidgets('拿不到吧名时退回默认排法', (tester) async {
      await _pumpCard(
        tester,
        settings: await _settings({'card_header_forum_first': true}),
        thread: _thread(forumName: ''),
      );

      expect(find.text('Gemini酱'), findsOneWidget);
      expect(find.byKey(const ValueKey('thread-card-user-pill')), findsNothing);
    });

    testWidgets('拿不到吧头像时用吧名首字兜底，不摆人形占位', (tester) async {
      await _pumpCard(
        tester,
        settings: await _settings({'card_header_forum_first': true}),
        thread: _thread(forumAvatar: ''),
      );

      expect(find.text('谷'), findsOneWidget);
    });

    testWidgets('窄屏 + 超长吧名与昵称：两边都省略，不溢出', (tester) async {
      await _pumpCard(
        tester,
        settings: await _settings({'card_header_forum_first': true}),
        thread: _thread(
          forumName: '某个名字特别特别长的吧用来试试省略号',
          nameShow: '一个名字特别特别长的贴吧用户昵称',
          name: 'a_very_long_tieba_username_for_ellipsis',
          ip: '某个特别长的发帖地',
        ),
        size: const Size(320, 640),
      );

      expect(tester.takeException(), isNull, reason: '头部排法不该把卡片撑破');
      expect(find.text('某个名字特别特别长的吧用来试试省略号吧'), findsOneWidget);
    });
  });

  group('设置项', () {
    test('默认关闭，切换后落盘并读得回来', () async {
      final settings = await _settings();
      expect(settings.cardHeaderForumFirst, isFalse);

      await settings.setCardHeaderForumFirst(true);
      expect(settings.cardHeaderForumFirst, isTrue);
      expect(
        (await SharedPreferences.getInstance()).getBool(
          'card_header_forum_first',
        ),
        isTrue,
      );

      final reopened = FrostedSettings(await SharedPreferences.getInstance());
      expect(reopened.cardHeaderForumFirst, isTrue);
    });

    testWidgets('「自定义显示」里有这一行，开关当场生效', (tester) async {
      final settings = await bootFrostedApp(tester);

      openSettingsCustom(tester.element(find.text('首页')));
      await tester.pumpAndSettle();

      final row = find.text('卡片左上显示吧名');
      expect(row, findsOneWidget);
      expect(find.textContaining('左上用户名（点进主页）'), findsOneWidget);

      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(settings.cardHeaderForumFirst, isTrue);
      expect(find.textContaining('左上吧名（点进贴吧）'), findsOneWidget);
      expect(
        (await SharedPreferences.getInstance()).getBool(
          'card_header_forum_first',
        ),
        isTrue,
      );
    });
  });
}
