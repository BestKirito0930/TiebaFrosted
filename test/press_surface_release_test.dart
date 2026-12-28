import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';

/// 测试画布 800×600，按钮 200×100 居中落在 (300,250)–(500,350)。
const _center = Offset(400, 300);

Widget _host(Widget child) => MediaQuery(
  data: const MediaQueryData(size: Size(800, 600)),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: SizedBox(
        width: 200,
        height: 100,
        child: ColoredBox(color: const Color(0xFF101010), child: child),
      ),
    ),
  ),
);

Widget _scrollHost(Widget child) => MediaQuery(
  data: const MediaQueryData(size: Size(800, 600)),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: ListView(
      children: [
        Padding(
          padding: const EdgeInsets.all(100),
          child: SizedBox(width: 400, height: 100, child: child),
        ),
        for (var i = 0; i < 8; i++)
          const SizedBox(
            height: 200,
            child: ColoredBox(color: Color(0xFF202020)),
          ),
      ],
    ),
  ),
);

Widget _surface({
  required WidgetStatesController states,
  required VoidCallback onPressed,
}) => PressSurface(
  fill: const Color(0xFF202020),
  shape: AppShape.all(12),
  statesController: states,
  onPressed: onPressed,
  child: const SizedBox.expand(),
);

bool _isPressed(WidgetStatesController states) =>
    states.value.contains(WidgetState.pressed);

void main() {
  testWidgets('长按后拖出按钮：按下态立即释放，不触发点击', (tester) async {
    final states = WidgetStatesController();
    addTearDown(states.dispose);
    var taps = 0;
    await tester.pumpWidget(
      _host(_surface(states: states, onPressed: () => taps++)),
    );

    final gesture = await tester.startGesture(_center);
    await tester.pump(const Duration(milliseconds: 200));
    expect(_isPressed(states), isTrue);

    await gesture.moveBy(const Offset(0, 150));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_isPressed(states), isFalse, reason: '拖出按钮后不应还亮着按下态');

    await gesture.up();
    await tester.pumpAndSettle();
    expect(_isPressed(states), isFalse);
    expect(taps, 0, reason: '拖出按钮松手不应触发点击');
  });

  testWidgets('普通点击仍触发一次并释放按下态', (tester) async {
    final states = WidgetStatesController();
    addTearDown(states.dispose);
    var taps = 0;
    await tester.pumpWidget(
      _host(_surface(states: states, onPressed: () => taps++)),
    );

    final gesture = await tester.startGesture(_center);
    await tester.pump(const Duration(milliseconds: 50));
    expect(_isPressed(states), isTrue);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(_isPressed(states), isFalse);
    expect(taps, 1);
  });

  testWidgets('滚动容器里的按钮长按拖动同样释放', (tester) async {
    final states = WidgetStatesController();
    addTearDown(states.dispose);
    await tester.pumpWidget(
      _scrollHost(_surface(states: states, onPressed: () {})),
    );

    final gesture = await tester.startGesture(const Offset(300, 150));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_isPressed(states), isTrue);

    await gesture.moveBy(const Offset(0, 150));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_isPressed(states), isFalse);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(_isPressed(states), isFalse);
  });
}
