import 'package:flutter/widgets.dart';
import 'package:prism_ui/theme_data.dart';
import 'package:prism_ui/ui_style.dart';

/// Shifts [base] by [delta] weight steps (1 step = 100 in CSS weight units),
/// clamped to `FontWeight.w100`..`FontWeight.w900`. Zero returns [base] as-is.
FontWeight shiftFontWeight(FontWeight base, int delta) {
  if (delta == 0) return base;
  final current = (base.value ~/ 100) - 1;
  final next = (current + delta).clamp(0, FontWeight.values.length - 1);
  return FontWeight.values[next];
}

/// Propagates an app-wide or preview-scoped font weight offset without touching
/// [ThemeData] (so adjusting weight never triggers [ThemeCrossFade]).
class FontWeightScope extends InheritedWidget {
  const FontWeightScope({
    super.key,
    required this.delta,
    required super.child,
  });

  final int delta;

  static int of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FontWeightScope>()?.delta ?? 0;

  static FontWeight resolve(BuildContext context, FontWeight base) =>
      shiftFontWeight(base, of(context));

  @override
  bool updateShouldNotify(FontWeightScope oldWidget) =>
      delta != oldWidget.delta;
}

/// Apple's iOS Dynamic Type scale at its default size, a dp per point, with
/// two steps it lacks: [display] for a dashboard figure, [pageTitle] for an app
/// bar.
enum AppTextStyle {
  display(40, 44, emphasizedWeight: FontWeight.w700),
  largeTitle(34, 41, emphasizedWeight: FontWeight.w700),
  title1(28, 34, emphasizedWeight: FontWeight.w700),
  pageTitle(24, 30, weight: FontWeight.w600, emphasizedWeight: FontWeight.w700),
  title2(22, 28, emphasizedWeight: FontWeight.w700),
  title3(20, 25),
  headline(17, 22, weight: FontWeight.w600),
  body(17, 22),
  callout(16, 21),
  subheadline(15, 20),
  footnote(13, 18),
  caption1(12, 16),
  caption2(11, 13);

  const AppTextStyle(
    this.size,
    this.leading, {
    this.weight = FontWeight.w400,
    this.emphasizedWeight = FontWeight.w600,
  });

  final double size;
  final double leading;
  final FontWeight weight;
  final FontWeight emphasizedWeight;

  TextStyle of(BuildContext context, {bool emphasized = false}) {
    final theme = Theme.of(context);
    final delta = FontWeightScope.of(context);
    final isM3 = UiStyleScope.of(context) == UiStyle.material3;
    if (isM3) {
      final spec = _m3Spec(this);
      final base = spec.size < 18
          ? theme.bodyTextStyle
          : theme.displayTextStyle;
      return base.copyWith(
        fontSize: spec.size,
        height: spec.leading / spec.size,
        fontWeight: shiftFontWeight(
          emphasized ? spec.emphasizedWeight : spec.weight,
          delta,
        ),
        letterSpacing: spec.letterSpacing,
      );
    }
    return _apply(
      size < title3.size ? theme.bodyTextStyle : theme.displayTextStyle,
      emphasized: emphasized,
      weightDelta: delta,
    );
  }

  /// For text sized to the shape it marks, such as a letter in an icon.
  static TextStyle custom(
    BuildContext context, {
    required double size,
    required double leading,
    FontWeight weight = FontWeight.w400,
  }) {
    final theme = Theme.of(context);
    final base = size < title3.size
        ? theme.bodyTextStyle
        : theme.displayTextStyle;
    final delta = FontWeightScope.of(context);
    return base.copyWith(
      fontSize: size,
      height: leading / size,
      fontWeight: shiftFontWeight(weight, delta),
      letterSpacing: 0,
    );
  }

  TextStyle _apply(
    TextStyle base, {
    required bool emphasized,
    int weightDelta = 0,
  }) => base.copyWith(
    fontSize: size,
    height: leading / size,
    fontWeight: shiftFontWeight(
      emphasized ? emphasizedWeight : weight,
      weightDelta,
    ),
    letterSpacing: 0,
  );
}

/// M3 Expressive CJK 强调型排版标尺（§3.3）。
({
  double size,
  double leading,
  FontWeight weight,
  FontWeight emphasizedWeight,
  double letterSpacing,
})
_m3Spec(AppTextStyle style) => switch (style) {
  AppTextStyle.display => (
    size: 36,
    leading: 44,
    weight: FontWeight.w500,
    emphasizedWeight: FontWeight.w700,
    letterSpacing: 0,
  ),
  AppTextStyle.largeTitle => (
    size: 32,
    leading: 40,
    weight: FontWeight.w500,
    emphasizedWeight: FontWeight.w700,
    letterSpacing: 0,
  ),
  AppTextStyle.title1 => (
    size: 28,
    leading: 36,
    weight: FontWeight.w500,
    emphasizedWeight: FontWeight.w600,
    letterSpacing: 0,
  ),
  AppTextStyle.pageTitle => (
    size: 22,
    leading: 28,
    weight: FontWeight.w500,
    emphasizedWeight: FontWeight.w600,
    letterSpacing: 0,
  ),
  AppTextStyle.title2 => (
    size: 24,
    leading: 32,
    weight: FontWeight.w500,
    emphasizedWeight: FontWeight.w600,
    letterSpacing: 0,
  ),
  AppTextStyle.title3 => (
    size: 18,
    leading: 26,
    weight: FontWeight.w500,
    emphasizedWeight: FontWeight.w600,
    letterSpacing: 0,
  ),
  AppTextStyle.headline => (
    size: 16,
    leading: 24,
    weight: FontWeight.w500,
    emphasizedWeight: FontWeight.w600,
    letterSpacing: 0.15,
  ),
  AppTextStyle.body => (
    size: 16,
    leading: 24,
    weight: FontWeight.w400,
    emphasizedWeight: FontWeight.w500,
    letterSpacing: 0.25,
  ),
  AppTextStyle.callout => (
    size: 15,
    leading: 22,
    weight: FontWeight.w500,
    emphasizedWeight: FontWeight.w600,
    letterSpacing: 0,
  ),
  AppTextStyle.subheadline => (
    size: 14,
    leading: 20,
    weight: FontWeight.w400,
    emphasizedWeight: FontWeight.w500,
    letterSpacing: 0.15,
  ),
  AppTextStyle.footnote => (
    size: 14,
    leading: 20,
    weight: FontWeight.w500,
    emphasizedWeight: FontWeight.w600,
    letterSpacing: 0.1,
  ),
  AppTextStyle.caption1 => (
    size: 12,
    leading: 16,
    weight: FontWeight.w400,
    emphasizedWeight: FontWeight.w600,
    letterSpacing: 0.3,
  ),
  AppTextStyle.caption2 => (
    size: 11,
    leading: 16,
    weight: FontWeight.w500,
    emphasizedWeight: FontWeight.w600,
    letterSpacing: 0.4,
  ),
};
