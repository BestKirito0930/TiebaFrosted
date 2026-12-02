import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/core/html_text.dart';
import 'package:tieba_frosted/data/cookie_vault.dart';
import 'package:tieba_frosted/data/image_cache.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/data/tab_cache.dart';
import 'package:tieba_frosted/ui/widgets/common.dart';
import 'package:tieba_frosted/ui/widgets/glyphs.dart';
import 'package:tieba_frosted/ui/widgets/profile_header.dart';

void main() {
  testWidgets('FrostedSlideHidden 滑出完成后自动 Offstage，露出时立即恢复', (
    tester,
  ) async {
    Widget build(bool hidden) => MediaQuery(
      data: const MediaQueryData(size: Size(400, 800)),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: FrostedSlideHidden(
          hidden: hidden,
          child: const SizedBox(height: 56, width: 400),
        ),
      ),
    );

    await tester.pumpWidget(build(false));
    expect(tester.widget<Offstage>(find.byType(Offstage)).offstage, isFalse);

    await tester.pumpWidget(build(true));
    // 动画进行中保持可见，避免滑出动画被提前吞掉。
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<Offstage>(find.byType(Offstage)).offstage, isFalse);

    // 滑出结束后切进 Offstage，撤掉顶/底栏毛玻璃的每帧合成开销。
    await tester.pumpAndSettle();
    expect(tester.widget<Offstage>(find.byType(Offstage)).offstage, isTrue);

    // 重新露出首帧立即解除 Offstage。
    await tester.pumpWidget(build(false));
    expect(tester.widget<Offstage>(find.byType(Offstage)).offstage, isFalse);
  });

  testWidgets('ChromeScrollListener 方向累积迟滞阈值可过滤微幅反向抖动', (tester) async {
    final reports = <bool>[];
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 800)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ChromeScrollListener(
            onHiddenChanged: reports.add,
            child: ListView.builder(
              controller: controller,
              itemCount: 80,
              itemBuilder: (_, i) => SizedBox(
                height: 80,
                child: Text('row $i'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 先向下滚过 240dp + 24dp 隐藏阈值，触发隐藏。
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(reports, isNotEmpty);
    expect(reports.last, isTrue);

    // 拖拽途中反向微抖 10dp（小于 16dp 恢复阈值），不应触发误恢复。
    final gesture = await tester.startGesture(const Offset(200, 400));
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();
    reports.clear();
    await gesture.moveBy(const Offset(0, 10));
    await tester.pump();
    expect(reports, isEmpty);

    // 继续向上滑动累计超过 16dp（10 + 12 = 22dp），重新露出顶/底栏。
    await gesture.moveBy(const Offset(0, 12));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(reports, contains(false));
  });

  test('parseTiebaPlainText 命中 LRU 缓存返回同一只读片段列表并正确解析表情和链接', () {
    const sample = '你好#(滑稽) 访问 https://tieba.baidu.com/p/123 看看';
    final first = parseTiebaPlainText(sample);
    final second = parseTiebaPlainText(sample);
    expect(identical(first, second), isTrue);
    expect(first.whereType<RichEmoticonNode>(), isNotEmpty);
    expect(first.whereType<RichLinkNode>().single.url, 'https://tieba.baidu.com/p/123');
    expect(() => first.add(const RichTextNode('x')), throwsUnsupportedError);
  });

  test('safeDecodeTargetWidth 保护超长图解码上限且不干涉原图模式', () {
    // 原图看图页 requestedWidth == null：不做限宽。
    expect(
      safeDecodeTargetWidth(
        intrinsicWidth: 1080,
        intrinsicHeight: 18000,
        requestedWidth: null,
      ),
      isNull,
    );
    // 普通图小于目标宽度不放大。
    expect(
      safeDecodeTargetWidth(
        intrinsicWidth: 400,
        intrinsicHeight: 300,
        requestedWidth: 768,
      ),
      isNull,
    );
    // 普通大图按请求宽度降采样。。。
    expect(
      safeDecodeTargetWidth(
        intrinsicWidth: 2400,
        intrinsicHeight: 1600,
        requestedWidth: 1080,
      ),
      1080,
    );
    // 超长截屏（高宽比 > 3）：自动收紧宽度控制 RGBA 显存面积。
    final longTarget = safeDecodeTargetWidth(
      intrinsicWidth: 1080,
      intrinsicHeight: 18000,
      requestedWidth: 1080,
    );
    expect(longTarget, isNotNull);
    expect(longTarget!, lessThanOrEqualTo(540));
    expect(longTarget, greaterThanOrEqualTo(240));
  });

  test('ProfileHeaderDelegate 对等价 actions 不触发误重建', () {
    final a = ProfileHeaderDelegate(
      topInset: 24,
      nameLine: 28,
      title: '测试吧',
      avatarUrl: 'https://example.com/a.jpg',
      onBack: () {},
      actions: [
        (glyph: FrostedGlyphs.search, tooltip: '搜索', onPressed: () {}),
        (glyph: FrostedGlyphs.more, tooltip: '更多', onPressed: () {}),
      ],
    );
    final b = ProfileHeaderDelegate(
      topInset: 24,
      nameLine: 28,
      title: '测试吧',
      avatarUrl: 'https://example.com/a.jpg',
      onBack: () {},
      actions: [
        (glyph: FrostedGlyphs.search, tooltip: '搜索', onPressed: () {}),
        (glyph: FrostedGlyphs.more, tooltip: '更多', onPressed: () {}),
      ],
    );
    final c = ProfileHeaderDelegate(
      topInset: 24,
      nameLine: 28,
      title: '测试吧',
      avatarUrl: 'https://example.com/a.jpg',
      onBack: () {},
      actions: [
        (glyph: FrostedGlyphs.edit, tooltip: '编辑资料', onPressed: () {}),
      ],
    );
    expect(b.shouldRebuild(a), isFalse);
    expect(c.shouldRebuild(a), isTrue);
  });

  test('FrostedStore 静默刷新 tbs 不触发全树 notifyListeners 且保留正则/通知缓存一致', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = LocalDb.inMemory();
    final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
    await store.init();
    await store.saveAccount(
      const AccountRecord(
        uid: '42',
        name: 'tester',
        bduss: 'BDUSS_1',
        stoken: 'STOKEN_1',
        tbs: 'old_tbs',
      ),
    );

    var notifications = 0;
    store.addListener(() => notifications++);

    await store.updateActiveTbsSilently('new_tbs_from_pb');
    expect(store.tbs, 'new_tbs_from_pb');
    expect(notifications, 0);

    // 验证同步落库：重新查询账号表已是新 tbs。
    final saved = await db.getAccounts();
    expect(saved.single.tbs, 'new_tbs_from_pb');

    // 验证屏蔽正则缓存与更新一致性。
    await store.addBlockRule(
      type: BlockRuleType.keyword,
      value: r'ad_\d+',
      isRegex: true,
    );
    expect(store.shouldBlock(text: '看这个 AD_9527'), isTrue);
    expect(store.shouldBlock(text: '正常帖子'), isFalse);

    // 验证通知状态内存缓存读写一致。
    store.saveNoticeState(
      '42',
      items: [
        {'id': 'n1'},
      ],
      seen: ['n1'],
      checkedAt: 1700000000,
    );
    final state = store.noticeState('42');
    expect(state['seen'], ['n1']);
    expect(state['at'], 1700000000);
  });

  test('TabSnapshotCache 支持大快照 Isolate 编解码且 clear 后不残留旧写入', () async {
    final dir = await Directory.systemTemp.createTemp('tieba_tab_perf_');
    try {
      final cache = TabSnapshotCache(cacheDirProvider: () async => dir);
      final bigThreads = [
        for (var i = 0; i < 40; i++)
          TiebaThread(
            id: 10000 + i,
            threadId: 10000 + i,
            title: '长标题测试帖子 #$i ${'内容片段' * 40}',
            abstractText: '摘要文本 ' * 80,
            forumName: '测试',
          ),
      ];
      await cache.saveFeedRec('u42', bigThreads);

      // 用全新实例模拟冷启动读盘，验证 > 32KB JSON 后台 Isolate 解码正确。
      final cold = TabSnapshotCache(cacheDirProvider: () async => dir);
      final restored = await cold.readFeedRec('u42');
      expect(restored, isNotNull);
      expect(restored!.length, 40);
      expect(restored.first.id, 10000);
      expect(restored.last.id, 10039);

      // 清空后再冷启动读应为空。
      await cold.clear();
      final afterClear = TabSnapshotCache(cacheDirProvider: () async => dir);
      expect(await afterClear.readFeedRec('u42'), isNull);
    } finally {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    }
  });
}
