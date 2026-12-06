import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tieba_frosted/ui/desktop_shortcuts.dart';

Future<void> _runAs(TargetPlatform platform, Future<void> Function() body) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

/// 起一个最小的应用：首页一个按钮，点它推一个可被 Esc 弹回的页面。
Future<void> _pumpApp(WidgetTester tester, {Widget? home}) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: DesktopShortcuts(
        navigatorKey: _navKey,
        child: WidgetsApp(
          navigatorKey: _navKey,
          color: const Color(0xFFFFFFFF),
          pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
              PageRouteBuilder<T>(
                settings: settings,
                pageBuilder: (context, _, _) => builder(context),
              ),
          home: home ?? const _Home(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: () => Navigator.of(context).push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => const Text('pushed'),
        ),
      ),
      child: const Text('home'),
    ),
  );
}

void main() {
  testWidgets('Esc 返回上一页', (tester) async {
    await _runAs(TargetPlatform.windows, () async {
      await _pumpApp(tester);
      await tester.tap(find.text('home'));
      await tester.pumpAndSettle();
      expect(find.text('pushed'), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text('pushed'), findsNothing, reason: 'Esc 应该把推入页弹掉');
      expect(find.text('home'), findsOneWidget);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    });
  });

  testWidgets('Alt+← 也能返回', (tester) async {
    await _runAs(TargetPlatform.windows, () async {
      await _pumpApp(tester);
      await tester.tap(find.text('home'));
      await tester.pumpAndSettle();
      expect(find.text('pushed'), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();

      expect(find.text('pushed'), findsNothing);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    });
  });

  testWidgets('Ctrl+1…4 派发切标签命令', (tester) async {
    await _runAs(TargetPlatform.windows, () async {
      final received = <DesktopCommand>[];
      final sub = DesktopShortcutBus.instance.commands.listen(received.add);
      addTearDown(sub.cancel);
      await _pumpApp(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.digit3);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.digit3);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(received, [DesktopCommand.tab3]);
    });
  });

  testWidgets('Ctrl+R 派发刷新命令', (tester) async {
    await _runAs(TargetPlatform.windows, () async {
      final received = <DesktopCommand>[];
      final sub = DesktopShortcutBus.instance.commands.listen(received.add);
      addTearDown(sub.cancel);
      await _pumpApp(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyR);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(received, [DesktopCommand.refreshTab]);
    });
  });

  testWidgets('输入框里按 Esc 不抢键（不弹页、不吞字符）', (tester) async {
    await _runAs(TargetPlatform.windows, () async {
      await _pumpApp(tester, home: const _Editable());
      await tester.tap(find.byType(EditableText));
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text('editing'), findsOneWidget, reason: '输入态下不应该返回');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    });
  });

  testWidgets('手机口径下不接管按键', (tester) async {
    await _runAs(TargetPlatform.android, () async {
      final received = <DesktopCommand>[];
      final sub = DesktopShortcutBus.instance.commands.listen(received.add);
      addTearDown(sub.cancel);
      await _pumpApp(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.digit2);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(received, isEmpty);
    });
  });
}

class _Editable extends StatelessWidget {
  const _Editable();

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('editing'),
        SizedBox(
          width: 200,
          child: EditableText(
            controller: TextEditingController(),
            focusNode: FocusNode(),
            style: const TextStyle(fontSize: 14),
            cursorColor: const Color(0xFF000000),
            backgroundCursorColor: const Color(0xFF888888),
          ),
        ),
      ],
    ),
  );
}
