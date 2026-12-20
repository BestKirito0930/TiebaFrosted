import 'package:flutter_test/flutter_test.dart';

import 'package:tieba_frosted/core/html_text.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/ui/pages/thread_page.dart';

void main() {
  group('帖内只看指定作者与关键词过滤', () {
    const sample = [
      TiebaPost(
        id: 101,
        floor: 2,
        authorId: 10,
        author: TiebaUser(id: 10, nameShow: '张三'),
        content: [RichTextNode('这款显卡性价比不错')],
      ),
      TiebaPost(
        id: 102,
        floor: 3,
        authorId: 20,
        author: TiebaUser(id: 20, nameShow: '李四'),
        content: [RichTextNode('确实，散热也稳')],
        subPosts: [
          TiebaSubPost(
            id: 201,
            author: TiebaUser(id: 30, nameShow: '王五'),
            content: [RichTextNode('楼中楼提到电源功率')],
          ),
        ],
      ),
      TiebaPost(
        id: 103,
        floor: 4,
        authorId: 10,
        author: TiebaUser(id: 10, nameShow: '张三'),
        content: [RichTextNode('补充一张跑分图')],
      ),
    ];

    test('按作者 UID 只看 TA 在本帖的楼层', () {
      final only = filterThreadPosts(sample, authorId: 10);
      expect(only.map((p) => p.floor).toList(), equals([2, 4]));
    });

    test('按关键词匹配正文、作者与楼中楼内容', () {
      expect(
        filterThreadPosts(sample, keyword: '显卡').map((p) => p.floor),
        equals([2]),
      );
      expect(
        filterThreadPosts(sample, keyword: '电源功率').map((p) => p.floor),
        equals([3]),
      );
      expect(
        filterThreadPosts(sample, authorId: 10, keyword: '跑分').map((p) => p.floor),
        equals([4]),
      );
    });
  });

  group('单帖本地阅读进度持久化', () {
    test('保存、读取、更新与删除单帖阅读进度', () async {
      final db = LocalDb.inMemory();
      expect(await db.getThreadProgress(999), isNull);

      await db.saveThreadProgress(
        const ThreadProgressRecord(
          threadId: 999,
          floor: 42,
          postId: 5566,
          page: 2,
          updatedAt: 1700000000000,
        ),
      );
      final saved = await db.getThreadProgress(999);
      expect(saved, isNotNull);
      expect(saved!.floor, equals(42));
      expect(saved.postId, equals(5566));
      expect(saved.page, equals(2));

      await db.deleteThreadProgress(999);
      expect(await db.getThreadProgress(999), isNull);
    });
  });
}
