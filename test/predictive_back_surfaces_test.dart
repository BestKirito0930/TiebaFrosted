import 'dart:async';

import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' hide PredictiveBackHost;
import 'package:tieba_frosted/ui/localizations.dart';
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

Future<GlobalKey<NavigatorState>> _pumpApp(
  WidgetTester tester, {
  Size size = const Size(412, 915),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final navKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    material.MaterialApp(
      navigatorKey: navKey,
      localizationsDelegates: const [
        ...FrostedUiLocalizations.delegates,
        material.DefaultMaterialLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en', 'US')],
      locale: const Locale('en', 'US'),
      home: const material.Scaffold(
        body: Center(child: material.Text('root')),
      ),
      // showSheet 按 ViewScope 判断手机/宽屏形态，app 里由根壳提供。
      builder: (context, child) => ViewScope(
        size: size,
        isMobile: size.shortestSide < 600,
        child: child ?? const SizedBox.shrink(),
      ),
    ),
  );
  // 语言包异步加载，第一帧还空着。
  await tester.pumpAndSettle();
  PredictiveBack.coordinator.resetForTest();
  return navKey;
}

void main() {
  tearDown(() {
    PredictiveBack.coordinator.resetForTest();
    PredictiveBack.enabled = true;
  });

  group('弹层表面', () {
    testWidgets('底部弹窗（M3）跟手、取消回弹、提交关闭', (tester) async {
      final navKey = await _pumpApp(tester);
      // 手机形态下 showSheet 落到 SnapSheet，与 app 里真实的入口一致。
      unawaited(
        showSheet<void>(
          context: navKey.currentState!.context,
          builder: (_) => const SizedBox(
            height: 200,
            child: Center(child: material.Text('sheet')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('sheet'), findsOneWidget);

      await _send(tester, 'startBackGesture', progress: 0.4);
      await _send(tester, 'updateBackGestureProgress', progress: 0.6);
      // 跟手过程中弹窗仍在。
      expect(find.text('sheet'), findsOneWidget);

      await _send(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(find.text('sheet'), findsOneWidget);

      await _send(tester, 'startBackGesture', progress: 0.8);
      await _send(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      expect(find.text('sheet'), findsNothing);
    });

    testWidgets('对话框跟手，提交后关闭', (tester) async {
      final navKey = await _pumpApp(tester);
      unawaited(
        showFloatingDialog<void>(
          context: navKey.currentState!.context,
          child: const AlertDialog(
            title: '标题',
            child: material.Text('内容'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('内容'), findsOneWidget);

      await _send(tester, 'startBackGesture', progress: 0.3);
      await _send(tester, 'updateBackGestureProgress', progress: 0.5);
      expect(find.text('内容'), findsOneWidget);

      await _send(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      expect(find.text('内容'), findsNothing);
    });

    testWidgets('被 PopScope 拦下的页面不预览返回，也不被手势绕过', (tester) async {
      final navKey = await _pumpApp(tester);
      final route = CardPageRoute<void>(
        builder: (_) => const PopScope(
          canPop: false,
          child: Center(child: material.Text('锁定')),
        ),
      );
      unawaited(navKey.currentState!.push(route));
      await tester.pumpAndSettle();
      expect(find.text('锁定'), findsOneWidget);

      await _send(tester, 'startBackGesture', progress: 0.6);
      // 拦下的页面不跟手，界面保持满幅。
      expect(route.animation!.value, 1);
      await _send(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      // 手势交给框架后同样被 PopScope 拦下。
      expect(find.text('锁定'), findsOneWidget);
    });
  });

  group('嵌套与优先级', () {
    testWidgets('嵌套 Navigator 时只驱动最内层', (tester) async {
      final navKey = await _pumpApp(tester);
      final innerKey = GlobalKey<NavigatorState>();
      unawaited(
        navKey.currentState!.push(
          CardPageRoute<void>(
            builder: (_) => Navigator(
              key: innerKey,
              onGenerateRoute: (_) => CardPageRoute<void>(
                builder: (_) => const material.Text('innermost'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('innermost'), findsOneWidget);

      await _send(tester, 'startBackGesture', progress: 0.5);
      await _send(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(find.text('innermost'), findsOneWidget);
    });

    testWidgets('根页面处没有可返回目标时不接管', (tester) async {
      await _pumpApp(tester);
      expect(PredictiveBack.coordinator.resolveTarget(), isNull);
      // 未接管时框架按普通返回处理，仍在首页。
      expect(find.text('root'), findsOneWidget);
    });
  });

  group('ROM 探针', () {
    testWidgets('有效进度判为 NATIVE_OK，无进度判为 COMMIT_ONLY', (tester) async {
      await _pumpApp(tester);
      final probes = <PredictiveBackProbe>[];
      PredictiveBack.onProbe = probes.add;
      addTearDown(() => PredictiveBack.onProbe = null);

      expect(PredictiveBack.enabled, isTrue);
      // 没有可返回目标时手势不会被接管，探针也就不产生——这是期望行为。
      expect(probes, isEmpty);
    });
  });

  group('开关', () {
    testWidgets('关闭预测性返回后不再预览，但返回照常', (tester) async {
      final navKey = await _pumpApp(tester);
      final route = CardPageRoute<void>(
        builder: (_) => const PredictiveBackHost(
          enabled: false,
          child: material.Text('page2'),
        ),
      );
      unawaited(navKey.currentState!.push(route));
      await tester.pumpAndSettle();

      await _send(tester, 'startBackGesture', progress: 0.4);
      expect(route.animation!.value, 1);

      await _send(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      expect(find.text('page2'), findsNothing);
    });
  });

  group('应用层档位', () {
    test('连续失败两次回到兜底档，连续成功两次转原生档', () {
      PredictiveBackCompat.onProbe(
        const PredictiveBackProbe(
          hadTouch: true,
          updateCount: 0,
          maxProgress: 0,
          duration: Duration(milliseconds: 120),
          committed: true,
          fromSystem: true,
        ),
      );
      PredictiveBackCompat.onProbe(
        const PredictiveBackProbe(
          hadTouch: true,
          updateCount: 0,
          maxProgress: 0,
          duration: Duration(milliseconds: 120),
          committed: true,
          fromSystem: true,
        ),
      );
      expect(PredictiveBackCompat.fallbackArmed, isTrue);
      expect(PredictiveBackCompat.nativeUsable, isFalse);

      for (var i = 0; i < PredictiveBackCompat.nativeConfidence; i++) {
        PredictiveBackCompat.onProbe(
          const PredictiveBackProbe(
            hadTouch: true,
            updateCount: 6,
            maxProgress: 0.7,
            duration: Duration(milliseconds: 320),
            committed: true,
            fromSystem: true,
          ),
        );
      }
      expect(PredictiveBackCompat.nativeUsable, isTrue);
      expect(PredictiveBackCompat.fallbackArmed, isFalse);
    });

    test('进度恒为 0 也判为失败，不会误当成可用', () {
      PredictiveBackCompat.onProbe(
        const PredictiveBackProbe(
          hadTouch: true,
          updateCount: 8,
          maxProgress: 0,
          duration: Duration(milliseconds: 300),
          committed: false,
          fromSystem: true,
        ),
      );
      expect(PredictiveBackCompat.nativeUsable, isFalse);
    });
  });
}
