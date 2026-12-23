import 'package:flutter/material.dart' as material;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' hide PredictiveBackHost;
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/predictive_back.dart';

Future<GlobalKey<NavigatorState>> _pumpApp(
  WidgetTester tester, {
  bool armed = true,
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
      home: const material.Scaffold(body: Center(child: material.Text('root'))),
      builder: (context, child) => PredictiveBackEdgeDetector(
        armed: armed,
        child: child ?? const SizedBox.shrink(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  PredictiveBack.coordinator.resetForTest();
  return navKey;
}

/// 从边缘拖到 [to]，中途每一段都推进一帧，模拟真实手指轨迹。
Future<void> _dragFromEdge(
  WidgetTester tester, {
  required Offset from,
  required Offset to,
  int steps = 12,
  bool release = true,
}) async {
  final gesture = await tester.startGesture(from);
  await tester.pump();
  for (var i = 1; i <= steps; i++) {
    final t = i / steps;
    await gesture.moveTo(Offset.lerp(from, to, t)!);
    await tester.pump(const Duration(milliseconds: 16));
  }
  if (release) {
    await gesture.up();
    await tester.pump();
  }
}

/// 关掉页内的 DragBackRouteMixin，单独验边缘识别器。
///
/// 它本来就认“朝阅读方向的任意横拖”，会盖住识别器的接管判定，测试里必须
/// 隔离掉，否则量到的是它而不是边缘兜底。
CardPageRoute<void> _edgeOnlyRoute(Widget child) =>
    CardPageRoute<void>(builder: (_) => child, dragBackEnabled: false);

void main() {
  tearDown(() {
    PredictiveBack.coordinator.resetForTest();
    PredictiveBack.enabled = true;
  });

  group('应用内边缘兜底', () {
    testWidgets('左边缘向右拖，页面跟手', (tester) async {
      final navKey = await _pumpApp(tester);
      final route = _edgeOnlyRoute(const material.Text('page2'));
      navKey.currentState!.push(route);
      await tester.pumpAndSettle();
      expect(route.animation!.value, 1);

      await _dragFromEdge(
        tester,
        from: const Offset(4, 570),
        to: const Offset(200, 570),
        release: false,
      );
      // 跟手中：路由已离开满幅。
      expect(route.animation!.value, lessThan(1));
      expect(route.animation!.value, greaterThan(0));
    });

    testWidgets('拖过阈值提交后关闭', (tester) async {
      final navKey = await _pumpApp(tester);
      final route = _edgeOnlyRoute(const material.Text('page2'));
      navKey.currentState!.push(route);
      await tester.pumpAndSettle();

      await _dragFromEdge(
        tester,
        from: const Offset(4, 570),
        to: const Offset(320, 570),
      );
      await tester.pumpAndSettle();
      expect(find.text('page2'), findsNothing);
    });

    testWidgets('拖一点点松手，弹回不关闭', (tester) async {
      final navKey = await _pumpApp(tester);
      final route = _edgeOnlyRoute(const material.Text('page2'));
      navKey.currentState!.push(route);
      await tester.pumpAndSettle();

      await _dragFromEdge(
        tester,
        from: const Offset(4, 570),
        to: const Offset(40, 570),
        steps: 4,
      );
      await tester.pumpAndSettle();
      expect(find.text('page2'), findsOneWidget);
      expect(route.animation!.value, closeTo(1, 0.01));
    });

    testWidgets('右边缘向左拖同样跟手（ColorOS 右侧失效的回归）', (tester) async {
      final navKey = await _pumpApp(tester);
      final route = _edgeOnlyRoute(const material.Text('page2'));
      navKey.currentState!.push(route);
      await tester.pumpAndSettle();

      await _dragFromEdge(
        tester,
        from: const Offset(408, 570),
        to: const Offset(200, 570),
        release: false,
      );
      expect(route.animation!.value, lessThan(1));
    });

    testWidgets('右边缘拖过阈值提交后关闭', (tester) async {
      final navKey = await _pumpApp(tester);
      final route = _edgeOnlyRoute(const material.Text('page2'));
      navKey.currentState!.push(route);
      await tester.pumpAndSettle();

      await _dragFromEdge(
        tester,
        from: const Offset(408, 570),
        to: const Offset(60, 570),
      );
      await tester.pumpAndSettle();
      expect(find.text('page2'), findsNothing);
    });

    testWidgets('armed=false 时完全不接管', (tester) async {
      final navKey = await _pumpApp(tester, armed: false);
      final route = _edgeOnlyRoute(const material.Text('page2'));
      navKey.currentState!.push(route);
      await tester.pumpAndSettle();

      await _dragFromEdge(
        tester,
        from: const Offset(4, 570),
        to: const Offset(320, 570),
        release: false,
      );
      expect(route.animation!.value, 1);
      expect(find.text('page2'), findsOneWidget);
    });

    testWidgets('屏幕中部起手不接管', (tester) async {
      final navKey = await _pumpApp(tester);
      final route = _edgeOnlyRoute(const material.Text('page2'));
      navKey.currentState!.push(route);
      await tester.pumpAndSettle();

      await _dragFromEdge(
        tester,
        from: const Offset(200, 570),
        to: const Offset(400, 570),
        release: false,
      );
      expect(route.animation!.value, 1);
    });

    testWidgets('条带之外的纵向位置不接管', (tester) async {
      final navKey = await _pumpApp(tester);
      final route = _edgeOnlyRoute(const material.Text('page2'));
      navKey.currentState!.push(route);
      await tester.pumpAndSettle();

      // 屏高 915，条带中心 0.62 → 567，半高 100 → 只认 467..667。
      await _dragFromEdge(
        tester,
        from: const Offset(4, 120),
        to: const Offset(320, 120),
        release: false,
      );
      expect(route.animation!.value, 1);
    });

    testWidgets('根页面处没有可返回目标，不接管也不崩', (tester) async {
      await _pumpApp(tester);
      expect(PredictiveBack.coordinator.resolveTarget(), isNull);
      await _dragFromEdge(
        tester,
        from: const Offset(4, 570),
        to: const Offset(320, 570),
      );
      await tester.pumpAndSettle();
      expect(find.text('root'), findsOneWidget);
    });

    testWidgets('RTL 下反向：从左边缘起手不算返回', (tester) async {
      final navKey = GlobalKey<NavigatorState>();
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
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
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: PredictiveBackEdgeDetector(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      PredictiveBack.coordinator.resetForTest();

      final route = _edgeOnlyRoute(const material.Text('page2'));
      navKey.currentState!.push(route);
      await tester.pumpAndSettle();

      // RTL 的返回边在右侧，从左边缘向右拖不该跟手。
      await _dragFromEdge(
        tester,
        from: const Offset(4, 570),
        to: const Offset(320, 570),
        release: false,
      );
      expect(route.animation!.value, 1);
    });
  });

  group('档位联动', () {
    test('armed 变化会推给监听者', () async {
      expect(PredictiveBackCompat.armedListenable.value, isTrue);
      // 连续两次失败 → 保持/回到兜底档。
      for (var i = 0; i < PredictiveBackCompat.fallbackConfidence; i++) {
        PredictiveBackCompat.onProbe(
          const PredictiveBackProbe(
            hadTouch: true,
            updateCount: 0,
            maxProgress: 0,
            duration: Duration(milliseconds: 100),
            committed: true,
            fromSystem: true,
          ),
        );
      }
      expect(PredictiveBackCompat.armedListenable.value, isTrue);

      for (var i = 0; i < PredictiveBackCompat.nativeConfidence; i++) {
        PredictiveBackCompat.onProbe(
          const PredictiveBackProbe(
            hadTouch: true,
            updateCount: 5,
            maxProgress: 0.6,
            duration: Duration(milliseconds: 300),
            committed: true,
            fromSystem: true,
          ),
        );
      }
      expect(PredictiveBackCompat.armedListenable.value, isFalse);
    });
  });
}
