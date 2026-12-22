import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:tieba_frosted/ui/pages/onboarding_page.dart';
import 'package:tieba_frosted/ui/pages/star_request_page.dart';

import 'support/app_boot.dart';

/// 2.0「求 Star」页的触发时机：第二次进入弹一次，之后永不再弹。
void main() {
  testWidgets('第一次进入不弹 Star 页，直接进主壳', (tester) async {
    final settings = await bootFrostedApp(tester, launches: 1);

    expect(settings.launchCount, 1);
    expect(settings.v2StarAsked, isFalse);
    expect(find.byType(StarRequestPage), findsNothing);
    expect(find.byType(AdaptiveShellScaffold), findsOneWidget);
  });

  testWidgets('第二次进入弹一次 Star 页，显示即记为已触发', (tester) async {
    final settings = await bootFrostedApp(tester, launches: 2);

    expect(settings.launchCount, 2);
    expect(find.byType(StarRequestPage), findsOneWidget);
    expect(find.text(StarRequestPage.title), findsOneWidget);
    // 「触发过」在页面显示的那一刻就落定，不等用户点按钮。
    expect(settings.v2StarAsked, isTrue);

    await tester.tap(find.text('先不用了'));
    await tester.pumpAndSettle();

    expect(find.byType(StarRequestPage), findsNothing);
    expect(find.byType(AdaptiveShellScaffold), findsOneWidget);
  });

  testWidgets('触发过一次以后，后面多少次进入都不再弹', (tester) async {
    final settings = await bootFrostedApp(
      tester,
      launches: 4,
      prefs: {'v2_star_asked': true},
    );

    expect(settings.launchCount, 4);
    expect(find.byType(StarRequestPage), findsNothing);
    expect(find.byType(AdaptiveShellScaffold), findsOneWidget);
  });

  testWidgets('欢迎页还没看完时先看欢迎页，看完才轮到 Star 页', (tester) async {
    final settings = await bootFrostedApp(
      tester,
      launches: 2,
      prefs: {'v2_welcome_shown': false},
    );

    expect(find.byType(OnboardingPage), findsOneWidget);
    expect(find.byType(StarRequestPage), findsNothing);
    expect(settings.v2StarAsked, isFalse);

    await settings.setV2WelcomeShown(true);
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingPage), findsNothing);
    expect(find.byType(StarRequestPage), findsOneWidget);
    expect(settings.v2StarAsked, isTrue);
  });

  testWidgets('四个标准视口下 Star 页零溢出', (tester) async {
    for (final viewport in const [
      Size(412, 915),
      Size(915, 412),
      Size(800, 1280),
      Size(1280, 800),
    ]) {
      await bootFrostedApp(tester, size: viewport, launches: 2);
      expect(find.byType(StarRequestPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
