import 'dart:async';

import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' hide PredictiveBackHost;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/ui/predictive_back.dart';

/// 从平台侧发一条预测性返回事件（与 Android 侧 `flutter/backgesture` 同格式）。
Future<void> _send(
  WidgetTester tester,
  String method, {
  double progress = 0,
  List<double>? touchOffset,
}) {
  final isGesture =
      method == 'startBackGesture' || method == 'updateBackGestureProgress';
  final args = isGesture
      ? <String, Object?>{
          'touchOffset': touchOffset ?? <double>[10, 300],
          'progress': progress,
          'swipeEdge': 0,
        }
      : null;
  unawaited(
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/backgesture',
      const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
      null,
    ),
  );
  return tester.pump();
}

CardPageRoute<void> _cardRoute(Widget child, {bool dragBack = true}) =>
    CardPageRoute<void>(
      builder: (_) => PredictiveBackHost(child: child),
      dragBackEnabled: dragBack,
    );

Future<GlobalKey<NavigatorState>> _pumpApp(WidgetTester tester) async {
  final navKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    material.MaterialApp(navigatorKey: navKey, home: const Text('root')),
  );
  return navKey;
}

void main() {
  testWidgets('拖动系统返回手势时卡片跟手，松手取消则回弹', (tester) async {
    final navKey = await _pumpApp(tester);
    final route = _cardRoute(const Text('page2'));
    unawaited(navKey.currentState!.push(route));
    await tester.pumpAndSettle();
    expect(route.animation!.value, 1);

    await _send(tester, 'startBackGesture', progress: 0.3);
    expect(route.animation!.value, closeTo(0.7, 0.01));

    await _send(tester, 'updateBackGestureProgress', progress: 0.6);
    expect(route.animation!.value, closeTo(0.4, 0.01));

    await _send(tester, 'cancelBackGesture');
    await tester.pumpAndSettle();
    expect(route.animation!.value, 1);
    expect(find.text('page2'), findsOneWidget);
  });

  testWidgets('松手提交后按普通返回处理', (tester) async {
    final navKey = await _pumpApp(tester);
    unawaited(navKey.currentState!.push(_cardRoute(const Text('page2'))));
    await tester.pumpAndSettle();

    await _send(tester, 'startBackGesture', progress: 0.8);
    await _send(tester, 'commitBackGesture');
    await tester.pumpAndSettle();

    expect(find.text('page2'), findsNothing);
    expect(find.text('root'), findsOneWidget);
  });

  testWidgets('只有最顶层页面跟手，下面的页面不动', (tester) async {
    final navKey = await _pumpApp(tester);
    final below = _cardRoute(const Text('page2'));
    unawaited(navKey.currentState!.push(below));
    await tester.pumpAndSettle();
    final top = _cardRoute(const Text('page3'));
    unawaited(navKey.currentState!.push(top));
    await tester.pumpAndSettle();

    await _send(tester, 'startBackGesture', progress: 0.4);
    expect(top.animation!.value, closeTo(0.6, 0.01));
    expect(below.animation!.value, 1);

    await _send(tester, 'cancelBackGesture');
    await tester.pumpAndSettle();
    expect(top.animation!.value, 1);
  });

  testWidgets('页内横拖关闭的页面仍预览系统返回：两者互相独立', (tester) async {
    // dragBackEnabled 只管「页内任意横拖」这条手势；系统预测性返回是另一回事。
    // 浏览类页面常常要关掉前者（免得拖选文字误触），却仍要后者。
    final navKey = await _pumpApp(tester);
    final route = _cardRoute(const Text('locked'), dragBack: false);
    unawaited(navKey.currentState!.push(route));
    await tester.pumpAndSettle();

    await _send(tester, 'startBackGesture', progress: 0.5);
    expect(route.animation!.value, closeTo(0.5, 0.01));

    await _send(tester, 'cancelBackGesture');
    await tester.pumpAndSettle();
    expect(route.animation!.value, 1);
    expect(find.text('locked'), findsOneWidget);

    await _send(tester, 'startBackGesture', progress: 0.9);
    await _send(tester, 'commitBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('locked'), findsNothing);
  });

  testWidgets('开关关掉后不跟手，松手仍按普通返回处理', (tester) async {
    final navKey = await _pumpApp(tester);
    final route = CardPageRoute<void>(
      builder: (_) =>
          const PredictiveBackHost(enabled: false, child: Text('page2')),
    );
    unawaited(navKey.currentState!.push(route));
    await tester.pumpAndSettle();

    await _send(tester, 'startBackGesture', progress: 0.4);
    expect(route.animation!.value, 1);

    await _send(tester, 'commitBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('page2'), findsNothing);
  });

  testWidgets('未显式指定时跟随设置里的开关', (tester) async {
    SharedPreferences.setMockInitialValues({'predictive_back': false});
    final settings = FrostedSettings(await SharedPreferences.getInstance());
    expect(settings.predictiveBack, isFalse);

    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ChangeNotifierProvider<FrostedSettings>.value(
        value: settings,
        child: material.MaterialApp(
          navigatorKey: navKey,
          home: const Text('root'),
        ),
      ),
    );
    final route = _cardRoute(const Text('page2'));
    unawaited(navKey.currentState!.push(route));
    await tester.pumpAndSettle();

    await _send(tester, 'startBackGesture', progress: 0.4);
    expect(route.animation!.value, 1);

    // 打开开关后立刻生效，不用重开页面。
    await settings.setPredictiveBack(true);
    await tester.pump();
    await _send(tester, 'startBackGesture', progress: 0.4);
    expect(route.animation!.value, closeTo(0.6, 0.01));

    await _send(tester, 'cancelBackGesture');
    await tester.pumpAndSettle();
  });

  testWidgets('国产 ROM 首帧发送 (0,0)/progress=0 时仍能在后续进度中升级为跟手预览', (tester) async {
    final navKey = await _pumpApp(tester);
    final route = _cardRoute(const Text('page2'));
    unawaited(navKey.currentState!.push(route));
    await tester.pumpAndSettle();

    await _send(tester, 'startBackGesture', progress: 0, touchOffset: [0, 0]);
    expect(route.animation!.value, 1);

    await _send(
      tester,
      'updateBackGestureProgress',
      progress: 0.45,
      touchOffset: [120, 300],
    );
    expect(route.animation!.value, closeTo(0.55, 0.01));

    await _send(tester, 'cancelBackGesture');
    await tester.pumpAndSettle();
    expect(route.animation!.value, 1);
    expect(find.text('page2'), findsOneWidget);
  });

  testWidgets('首帧 (0,0)/progress=0 后直接提交仍可正常返回上一页', (tester) async {
    final navKey = await _pumpApp(tester);
    final route = _cardRoute(const Text('page2'));
    unawaited(navKey.currentState!.push(route));
    await tester.pumpAndSettle();

    await _send(tester, 'startBackGesture', progress: 0, touchOffset: [0, 0]);
    await _send(tester, 'commitBackGesture');
    await tester.pumpAndSettle();

    expect(find.text('page2'), findsNothing);
    expect(find.text('root'), findsOneWidget);
  });
}
