import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tieba_frosted/core/proto_wire.dart';
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/data/proto_codec.dart';
import 'package:tieba_frosted/data/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('推荐流 Personalized 负反馈解析', () {
    test('decodePersonalizedResponse 解析 thread_personalized 并挂载 dislikeReasons', () {
      // 构造 ThreadInfo (tid=12345, title="测试推荐帖")
      final threadW = ProtoWriter()
        ..writeInt64(1, 12345)
        ..writeInt64(2, 12345)
        ..writeString(3, '测试推荐帖');

      // 构造 DislikeReason { reason=1, id=2, extra=3 }
      final r1 = ProtoWriter()
        ..writeString(1, '不感兴趣')
        ..writeInt32(2, 1)
        ..writeString(3, 'ext_a');
      final r2 = ProtoWriter()
        ..writeString(1, '内容质量差')
        ..writeInt32(2, 7)
        ..writeString(3, 'ext_b');

      // 构造 ThreadPersonalized { tid=1, dislikeResource=5 }
      final tpW = ProtoWriter()
        ..writeUint64(1, 12345)
        ..writeMessage(5, r1.toBytes())
        ..writeMessage(5, r2.toBytes());

      final dataW = ProtoWriter()
        ..writeMessage(2, threadW.toBytes())
        ..writeMessage(7, tpW.toBytes());

      final respW = ProtoWriter()..writeMessage(2, dataW.toBytes());
      final res = TiebaProtoCodec.decodePersonalizedResponse(respW.toBytes());

      expect(res.threads.length, equals(1));
      expect(res.threads.first.effectiveId, equals(12345));
      expect(res.threads.first.dislikeReasons.length, equals(2));
      expect(res.threads.first.dislikeReasons[0].reason, equals('不感兴趣'));
      expect(res.threads.first.dislikeReasons[1].id, equals(7));
      expect(res.threads.first.dislikeReasons[1].extra, equals('ext_b'));
    });
  });

  group('关注贴吧排序与页内筛选', () {
    const forums = [
      FollowedForum(
        forumId: 1,
        forumName: '显卡',
        levelId: 12,
        curScore: 3000,
        isSign: true,
      ),
      FollowedForum(
        forumId: 2,
        forumName: 'Android',
        levelId: 8,
        curScore: 500,
        isSign: false,
      ),
      FollowedForum(
        forumId: 3,
        forumName: '图拉丁',
        levelId: 10,
        curScore: 1200,
        isSign: false,
      ),
      FollowedForum(
        forumId: 4,
        forumName: 'flutter',
        levelId: 6,
        curScore: 200,
        isSign: true,
      ),
    ];

    test('未签优先将未签贴吧排在前面且保留置顶优先', () {
      final res = sortAndFilterFollowedForums(
        forums,
        topForums: const {'flutter'},
        mode: ForumSortMode.unsignedFirst,
      );
      expect(
        res.map((f) => f.forumName).toList(),
        equals(['flutter', '图拉丁', 'Android', '显卡']),
      );
    });

    test('按名称排序与关键词筛选组合生效', () {
      final byName = sortAndFilterFollowedForums(
        forums,
        mode: ForumSortMode.name,
      );
      expect(
        byName.map((f) => f.forumName).toList(),
        equals(['Android', 'flutter', '图拉丁', '显卡']),
      );

      final filtered = sortAndFilterFollowedForums(
        forums,
        keyword: 'AND',
      );
      expect(filtered.map((f) => f.forumName).toList(), equals(['Android']));
    });

    test('forumSortMode 持久化落盘与安全读取', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = FrostedSettings(prefs);
      expect(settings.forumSortMode, equals(ForumSortMode.level));

      await settings.setForumSortMode(ForumSortMode.unsignedFirst);
      final reloaded = FrostedSettings(prefs);
      expect(reloaded.forumSortMode, equals(ForumSortMode.unsignedFirst));
    });
  });
}
