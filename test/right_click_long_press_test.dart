import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tieba_frosted/ui/right_click_long_press.dart';

/// 被探针包住的目标：同时挂了 onTap 与 onLongPress，用来区分两者。
class _Target extends StatelessWidget {
  const _Target({required this.onTap, required this.onLongPress});

  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    onLongPress: onLongPress,
    child: const SizedBox.expand(),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required VoidCallback onTap,
  required VoidCallback onLongPress,
}) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: RightClickLongPress(
        child: _Target(onTap: onTap, onLongPress: onLongPress),
      ),
    ),
  );
}

Future<void> _rightClickDown(WidgetTester tester, {int pointer = 1}) async {
  await tester.sendEventToBinding(
    PointerDownEvent(
      pointer: pointer,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
      position: const Offset(200, 300),
    ),
  );
}

Future<void> _rightClickUp(WidgetTester tester, {int pointer = 1}) async {
  await tester.sendEventToBinding(
    PointerUpEvent(
      pointer: pointer,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
      position: const Offset(200, 300),
    ),
  );
}

/// 在指定平台口径下跑完测试体，结束时必定还原（否则框架会判测试脏）。
Future<void> _runAs(
  TargetPlatform platform,
  Future<void> Function() body,
) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

void main() {
  testWidgets('按住右键 650ms 触发一次 onLongPress，且不会触发 onTap', (tester) async {
    await _runAs(TargetPlatform.windows, () async {
      var taps = 0;
      var longPresses = 0;
      await _pump(
        tester,
        onTap: () => taps++,
        onLongPress: () => longPresses++,
      );

      await _rightClickDown(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      expect(longPresses, 1, reason: '右键按住应等价于长按');
      expect(taps, 0, reason: '右键不能让 onTap 跟着触发');

      await tester.pump(const Duration(seconds: 1));
      expect(taps, 0);
      expect(longPresses, 1, reason: '同一个手势只应触发一次');
    });
  });

  testWidgets('右键快速点一下就触发长按（桌面靠「点」出菜单）', (tester) async {
    await _runAs(TargetPlatform.windows, () async {
      var taps = 0;
      var longPresses = 0;
      await _pump(
        tester,
        onTap: () => taps++,
        onLongPress: () => longPresses++,
      );

      await _rightClickDown(tester);
      await tester.pump(const Duration(milliseconds: 80));
      await _rightClickUp(tester);
      await tester.pump(const Duration(milliseconds: 700));

      expect(longPresses, 1, reason: '右键点一下就该等价于长按');
      expect(taps, 0, reason: '右键点击也不该触发 onTap');
    });
  });

  testWidgets('右键拖动不会触发长按', (tester) async {
    await _runAs(TargetPlatform.windows, () async {
      var longPresses = 0;
      await _pump(tester, onTap: () {}, onLongPress: () => longPresses++);

      await _rightClickDown(tester);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.sendEventToBinding(
        const PointerMoveEvent(
          pointer: 1,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
          position: Offset(320, 300),
          delta: Offset(120, 0),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));

      expect(longPresses, 0, reason: '右键拖动（拖选 / 拖窗口）不该弹菜单');
    });
  });

  testWidgets('右键之后按左键会取消挂起的合成按压', (tester) async {
    await _runAs(TargetPlatform.windows, () async {
      var longPresses = 0;
      await _pump(tester, onTap: () {}, onLongPress: () => longPresses++);

      await _rightClickDown(tester);
      await tester.pump(const Duration(milliseconds: 60));
      await _rightClickUp(tester);
      // 用户没等菜单出来就去点了别处：一次成对的鼠标左键单击。
      await tester.sendEventToBinding(
        const PointerDownEvent(
          pointer: 2,
          kind: PointerDeviceKind.mouse,
          buttons: kPrimaryMouseButton,
          position: Offset(100, 100),
        ),
      );
      await tester.pump(const Duration(milliseconds: 40));
      await tester.sendEventToBinding(
        const PointerUpEvent(
          pointer: 2,
          kind: PointerDeviceKind.mouse,
          buttons: kPrimaryMouseButton,
          position: Offset(100, 100),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));

      expect(longPresses, 0, reason: '左键按下后不该再冒出右键菜单');
    });
  });

  testWidgets('左键点击完全不受影响', (tester) async {
    await _runAs(TargetPlatform.windows, () async {
      var taps = 0;
      var longPresses = 0;
      await _pump(
        tester,
        onTap: () => taps++,
        onLongPress: () => longPresses++,
      );

      await tester.tapAt(const Offset(200, 300));
      await tester.pump(const Duration(milliseconds: 700));

      expect(taps, 1);
      expect(longPresses, 0);
    });
  });

  testWidgets('手机口径下不接管右键', (tester) async {
    await _runAs(TargetPlatform.android, () async {
      var longPresses = 0;
      await _pump(tester, onTap: () {}, onLongPress: () => longPresses++);

      await _rightClickDown(tester);
      await tester.pump(const Duration(milliseconds: 700));

      expect(longPresses, 0);
    });
  });
}
