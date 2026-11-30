import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tieba_frosted/ui/widgets/press_scale.dart';

Widget _single() => const MediaQuery(
  data: MediaQueryData(size: Size(200, 200)),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: PressScale(
        scale: 0.9,
        child: SizedBox(
          width: 100,
          height: 100,
          child: ColoredBox(color: Color(0xFF202020)),
        ),
      ),
    ),
  ),
);

Widget _list() => MediaQuery(
  data: const MediaQueryData(size: Size(400, 600)),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: ListView(
      children: [
        for (var i = 0; i < 10; i++)
          const SizedBox(
            height: 100,
            child: PressScale(
              scale: 0.9,
              child: ColoredBox(color: Color(0xFF202020)),
            ),
          ),
      ],
    ),
  ),
);

/// 当前按压缩放值（`PressScale` 里那层 `Transform.scale` 的 X 轴缩放）。
///
/// 不能用 `getMaxScaleOnAxis()`：`Transform.scale` 的 Z 轴恒为 1，
/// 缩小到 0.9 时取最大值会得到 1。
double _scaleOf(WidgetTester tester, {int index = 0}) {
  final transforms = tester
      .widgetList<Transform>(
        find.descendant(
          of: find.byType(PressScale),
          matching: find.byType(Transform),
        ),
      )
      .toList();
  return transforms[index].transform.storage[0];
}

void main() {
  testWidgets('按住一小会儿才缩小，松手回弹', (tester) async {
    await tester.pumpWidget(_single());
    final center = tester.getCenter(find.byType(PressScale));

    final gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 30));
    expect(_scaleOf(tester), closeTo(1.0, 0.001), reason: '刚按下不缩');

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(_scaleOf(tester), closeTo(0.9, 0.01), reason: '停住后缩下去');

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_scaleOf(tester), closeTo(1.0, 0.001), reason: '松手回到原尺寸');
  });

  testWidgets('按下后一滑动就不缩，也不留回弹', (tester) async {
    await tester.pumpWidget(_single());
    final center = tester.getCenter(find.byType(PressScale));

    final gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 30));
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_scaleOf(tester), closeTo(1.0, 0.001), reason: '滑动全程保持原尺寸');

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_scaleOf(tester), closeTo(1.0, 0.001));
  });

  testWidgets('已经缩下去后开始拖动，立即归零而不是播回弹', (tester) async {
    await tester.pumpWidget(_single());
    final center = tester.getCenter(find.byType(PressScale));

    final gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(_scaleOf(tester), closeTo(0.9, 0.01));

    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(
      _scaleOf(tester),
      closeTo(1.0, 0.001),
      reason: '一帧内归零，不是 140ms 的回弹动画',
    );

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('列表滑动时卡片完全不缩放', (tester) async {
    await tester.pumpWidget(_list());

    // 先按住一张卡：确认手势确实到达了 PressScale（缩得下去）。
    final hold = await tester.startGesture(
      tester.getCenter(find.byType(PressScale).first),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(_scaleOf(tester), closeTo(0.9, 0.01));
    await hold.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_scaleOf(tester), closeTo(1.0, 0.001));

    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pump();

    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.pixels, greaterThan(0), reason: '列表确实滚动了');

    final transforms = tester.widgetList<Transform>(
      find.descendant(
        of: find.byType(PressScale),
        matching: find.byType(Transform),
      ),
    );
    expect(transforms, isNotEmpty);
    for (final t in transforms) {
      expect(
        t.transform.storage[0],
        closeTo(1.0, 0.001),
        reason: '滑动过程中卡片不该缩',
      );
    }
  });
}
