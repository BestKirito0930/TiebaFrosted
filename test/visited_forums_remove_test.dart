import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' show PrismApp, UiStyle, ViewScope;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/data/cookie_vault.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/visited_forums_bar.dart';

const _visits = [
  HistoryRecord(
    type: 1,
    itemId: '原神',
    title: '原神吧',
    subtitle: '贴吧',
    timestamp: 100,
  ),
  HistoryRecord(
    type: 1,
    itemId: '崩坏',
    title: '崩坏吧',
    subtitle: '贴吧',
    timestamp: 200,
  ),
];

Future<void> _pumpBar(
  WidgetTester tester, {
  required ValueChanged<HistoryRecord> onTap,
  ValueChanged<HistoryRecord>? onRemove,
  UiStyle uiStyle = UiStyle.prism,
}) async {
  await tester.pumpWidget(
    PrismApp(
      theme: frostedTheme(
        brightness: Brightness.light,
        accentArgb: defaultAccent.toARGB32(),
        uiStyle: uiStyle,
      ),
      builder: (context, child) => ViewScope(
        size: MediaQuery.sizeOf(context),
        isMobile: true,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Center(
        child: SizedBox(
          width: 400,
          child: VisitedForumsBar(
            forums: _visits,
            onForumTap: onTap,
            onForumRemove: onRemove,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('FrostedStore 经过贴吧删除', () {
    test('可按吧删除单条浏览记录并通知首页刷新，其余记录保留', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = LocalDb.inMemory();
      final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
      await store.init();
      for (final record in _visits) {
        await db.upsertHistory(record);
      }
      await store.reloadVisitedForums();
      expect(store.visitedForums.map((h) => h.itemId).toList(), ['崩坏', '原神']);

      final version = store.visitedForumsVersion;
      var notified = 0;
      store.addListener(() => notified++);
      await store.removeVisitedForum('原神');

      expect(store.visitedForums.map((h) => h.itemId).toList(), ['崩坏']);
      expect(store.visitedForumsVersion, greaterThan(version));
      expect(notified, greaterThan(0));
      expect((await db.getHistory(type: 1)).map((h) => h.itemId).toList(), [
        '崩坏',
      ], reason: '只删浏览历史，不影响其他记录');
    });

    test('清空贴吧浏览历史后同步刷新经过贴吧', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = LocalDb.inMemory();
      final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
      await store.init();
      for (final record in _visits) {
        await db.upsertHistory(record);
      }
      await store.clearVisitedForums();
      expect(store.visitedForums, isEmpty);
    });
  });

  group('VisitedForumsBar 交互', () {
    testWidgets('长按某个吧触发单独移除，轻点仍是进入该吧', (tester) async {
      final tapped = <String>[];
      final removed = <String>[];
      await _pumpBar(
        tester,
        onTap: (r) => tapped.add(r.itemId),
        onRemove: (r) => removed.add(r.itemId),
      );

      await tester.longPress(find.text('原神吧'));
      await tester.pump();
      expect(removed, ['原神']);

      await tester.tap(find.text('崩坏吧'));
      await tester.pump();
      expect(tapped, ['崩坏']);
      expect(removed, ['原神']);
    });

    testWidgets('M3 AssistChip 样式下长按同样能单独移除', (tester) async {
      final removed = <String>[];
      await _pumpBar(
        tester,
        uiStyle: UiStyle.material3,
        onTap: (_) {},
        onRemove: (r) => removed.add(r.itemId),
      );

      await tester.longPress(find.text('崩坏吧'));
      await tester.pump();
      expect(removed, ['崩坏']);
    });
  });
}
