import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/data/tab_cache.dart';

/// 动态页「上次刷到这里」的续看锚点：只测 [TabSnapshotCache] 的读写契约，
/// 不 pumpWidget（滚动恢复依赖真实列表几何，放在设备上验）。
void main() {
  group('续看锚点存取（内存模式）', () {
    late TabSnapshotCache cache;

    setUp(() {
      cache = TabSnapshotCache();
      // 目录提供器返回 null：读写全部落在内存表里，不碰磁盘。
      cache.configureForTesting(() async => null);
    });

    test('写进去的位置能原样读回来', () async {
      await cache.saveFeedAnchor(
        '1001',
        slot: 'feed_rec',
        id: '9527',
        offset: 128,
      );

      final anchor = await cache.readFeedAnchor('1001', slot: 'feed_rec');
      expect(anchor, isNotNull);
      expect(anchor!.id, '9527');
      expect(anchor.offset, 128);
    });

    test('写锚点不会清掉同一槽位里已有的 items', () async {
      await cache.saveFeedRec('1001', const [
        TiebaThread(id: 11, threadId: 11, title: '第一条'),
        TiebaThread(id: 12, threadId: 12, title: '第二条'),
      ]);

      await cache.saveFeedAnchor(
        '1001',
        slot: 'feed_rec',
        id: '12',
        offset: 40,
      );

      final threads = await cache.readFeedRec('1001');
      expect(threads, isNotNull, reason: '锚点不能把整份列表挤掉');
      expect(threads!.map((t) => t.title), ['第一条', '第二条']);
      expect(threads.map((t) => t.id), [11, 12]);

      final anchor = await cache.readFeedAnchor('1001', slot: 'feed_rec');
      expect(anchor?.id, '12');
      expect(anchor?.offset, 40);
    });

    test('整份重写 items（上滑加载更多）时锚点跟着保留', () async {
      await cache.saveFeedRec('1001', const [
        TiebaThread(id: 11, threadId: 11, title: '第一条'),
      ]);
      await cache.saveFeedAnchor(
        '1001',
        slot: 'feed_rec',
        id: '11',
        offset: 24,
      );
      // 加载更多会把列表整份再存一遍，锚点不能被这次写盘抹掉。
      await cache.saveFeedRec('1001', const [
        TiebaThread(id: 11, threadId: 11, title: '第一条'),
        TiebaThread(id: 12, threadId: 12, title: '第二条'),
      ]);

      final anchor = await cache.readFeedAnchor('1001', slot: 'feed_rec');
      expect(anchor?.id, '11');
      expect(anchor?.offset, 24);
      expect((await cache.readFeedRec('1001'))?.length, 2);
    });

    test('推荐与关注各用各的槽位，互不串味', () async {
      await cache.saveFeedAnchor('1001', slot: 'feed_rec', id: '11', offset: 7);
      await cache.saveFeedAnchor(
        '1001',
        slot: 'feed_concern',
        id: '22',
        offset: 3,
      );

      expect((await cache.readFeedAnchor('1001', slot: 'feed_rec'))?.id, '11');
      expect(
        (await cache.readFeedAnchor('1001', slot: 'feed_concern'))?.id,
        '22',
      );
    });

    test('没有锚点、槽位不存在、换账号都返回 null', () async {
      await cache.saveFeedRec('1001', const [
        TiebaThread(id: 11, threadId: 11, title: '只有列表没有锚点'),
      ]);

      expect(await cache.readFeedAnchor('1001', slot: 'feed_rec'), isNull);
      expect(await cache.readFeedAnchor('1001', slot: 'feed_concern'), isNull);
      expect(await cache.readFeedAnchor('1002', slot: 'feed_rec'), isNull);
    });

    test('id 为空白时既不写也不读出空锚点', () async {
      await cache.saveFeedAnchor(
        '1001',
        slot: 'feed_rec',
        id: '   ',
        offset: 9,
      );
      expect(await cache.readFeedAnchor('1001', slot: 'feed_rec'), isNull);
    });

    test('负偏移归零，别让恢复位置算出界', () async {
      await cache.saveFeedAnchor(
        '1001',
        slot: 'feed_rec',
        id: '11',
        offset: -30,
      );
      final anchor = await cache.readFeedAnchor('1001', slot: 'feed_rec');
      expect(anchor?.id, '11');
      expect(anchor?.offset, 0);
    });
  });

  group('损坏的锚点（磁盘槽位）', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'tieba_feed_anchor_test_',
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    /// 直接往缓存目录里塞一份「已经坏了」的槽位文件。
    Future<void> writeSlot(String name, String raw) async {
      final dir = Directory(p.join(tempDir.path, 'tieba_tab_cache'));
      if (!await dir.exists()) await dir.create(recursive: true);
      await File(p.join(dir.path, '$name.json')).writeAsString(raw);
    }

    test('anchor 不是对象时返回 null', () async {
      final cache = TabSnapshotCache(cacheDirProvider: () async => tempDir);
      await writeSlot('1001_feed_rec', '{"items": [], "anchor": "坏数据"}');
      expect(await cache.readFeedAnchor('1001', slot: 'feed_rec'), isNull);
    });

    test('anchor 里没有 id 时返回 null', () async {
      final cache = TabSnapshotCache(cacheDirProvider: () async => tempDir);
      await writeSlot(
        '1001_feed_rec',
        '{"items": [], "anchor": {"offset": 12}}',
      );
      expect(await cache.readFeedAnchor('1001', slot: 'feed_rec'), isNull);
    });

    test('整个槽位不是合法 JSON 时返回 null', () async {
      final cache = TabSnapshotCache(cacheDirProvider: () async => tempDir);
      await writeSlot('1001_feed_rec', '{这不是 JSON');
      expect(await cache.readFeedAnchor('1001', slot: 'feed_rec'), isNull);
    });

    test('offset 是字符串时容错读成数字', () async {
      final cache = TabSnapshotCache(cacheDirProvider: () async => tempDir);
      await writeSlot(
        '1001_feed_rec',
        '{"items": [], "anchor": {"id": "9527", "offset": "216"}}',
      );
      final anchor = await cache.readFeedAnchor('1001', slot: 'feed_rec');
      expect(anchor?.id, '9527');
      expect(anchor?.offset, 216);
    });
  });
}
