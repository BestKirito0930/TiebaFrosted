import 'package:flutter/material.dart' as material;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/widgets/common.dart';
import 'package:tieba_frosted/ui/widgets/forum_card.dart';
import 'package:tieba_frosted/ui/widgets/remote_image.dart';

Future<material.Widget> _host(Widget child) async => material.MaterialApp(
  localizationsDelegates: FrostedUiLocalizations.delegates,
  supportedLocales: const [Locale('en', 'US')],
  locale: const Locale('en', 'US'),
  home: material.Scaffold(
    body: Center(child: SizedBox(width: 190, child: child)),
  ),
);

FrostedTag _tag(WidgetTester tester) =>
    tester.widget<FrostedTag>(find.byType(FrostedTag));

/// 卡片用的是 prism_ui 自己的主题（`context.colorScheme`），不是 Material 那套。
ColorScheme _scheme(WidgetTester tester) =>
    tester.element(find.byType(FrostedTag)).colorScheme;

void main() {
  testWidgets('网格卡片画出吧头像', (tester) async {
    await tester.pumpWidget(
      await _host(
        const ForumCard(
          name: '口袋妖怪',
          avatar: 'https://tieba.baidu.com/forum_avatar/pokemon.jpg',
          levelId: 14,
          compact: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final avatar = tester.widget<RemoteImage>(find.byType(RemoteImage));
    expect(avatar.url, contains('forum_avatar'));
    expect(avatar.width, 26);
    expect(avatar.height, 26);
    expect(find.text('口袋妖怪吧'), findsOneWidget);
  });

  testWidgets('没签到的等级徽章用主题色、不带对勾', (tester) async {
    await tester.pumpWidget(
      await _host(
        const ForumCard(name: '口袋妖怪', levelId: 14, compact: true),
      ),
    );
    await tester.pumpAndSettle();

    final tag = _tag(tester);
    expect(tag.label, 'Lv.14');
    expect(tag.icon, isNull);
    expect(tag.color, _scheme(tester).primary);
    expect(tag.color, isNot(_scheme(tester).onSurfaceVariant));
  });

  testWidgets('签到完成的等级徽章变灰并在末尾打勾', (tester) async {
    await tester.pumpWidget(
      await _host(
        const ForumCard(
          name: '口袋妖怪',
          levelId: 14,
          isSigned: true,
          compact: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tag = _tag(tester);
    expect(tag.label, 'Lv.14');
    expect(tag.icon, Glyphs.check);
    expect(tag.color, _scheme(tester).onSurfaceVariant);
    expect(tag.color, isNot(_scheme(tester).primary));
  });

  testWidgets('单列卡片同样用灰底对勾，不再多挂一个「已签」标签', (tester) async {
    await tester.pumpWidget(
      await _host(
        const ForumCard(
          name: '口袋妖怪',
          levelId: 14,
          isSigned: true,
          subtitle: 'Lv.14 · 经验 200/300',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(_tag(tester).icon, Glyphs.check);
    expect(find.text('已签'), findsNothing);
    expect(find.text('Lv.14'), findsOneWidget);
  });
}
