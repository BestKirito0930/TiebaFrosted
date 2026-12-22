import 'package:flutter/widgets.dart';
import 'package:prism_ui/card_surface.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/motion.dart';
import 'package:prism_ui/press_surface.dart';
import 'package:prism_ui/shape.dart';
import 'package:prism_ui/surface.dart';
import 'package:prism_ui/theme_data.dart';
import 'package:prism_ui/typography.dart';
import 'package:prism_ui/ui_style.dart';

enum FabSize { small, regular, circular, large, extended }

enum FabTone { primary, secondary, tertiary, surface }

/// Material 3 Expressive Floating Action Button.
///
/// 支持 `small`（40dp/12dp）、`regular`（56dp/16dp）、`circular`（64dp 正圆，
/// 专用于与 M3 Expressive 悬浮底栏并排）、`large`（96dp/28dp）与随滚动折叠的
/// `extended`（56dp 高，[extended] 为 false 时平滑收起为方形常规 FAB）。
class FloatingActionButton extends StatelessWidget {
  const FloatingActionButton({
    super.key,
    required this.onPressed,
    required this.icon,
    this.onLongPress,
    this.tooltip,
    this.tone = FabTone.primary,
    this.size = FabSize.regular,
    this.elevation = 3,
  }) : label = null,
       extended = false;

  const FloatingActionButton.small({
    super.key,
    required this.onPressed,
    required this.icon,
    this.onLongPress,
    this.tooltip,
    this.tone = FabTone.primary,
    this.elevation = 3,
  }) : size = FabSize.small,
       label = null,
       extended = false;

  const FloatingActionButton.circular({
    super.key,
    required this.onPressed,
    required this.icon,
    this.onLongPress,
    this.tooltip,
    this.tone = FabTone.primary,
    this.elevation = 3,
  }) : size = FabSize.circular,
       label = null,
       extended = false;

  const FloatingActionButton.large({
    super.key,
    required this.onPressed,
    required this.icon,
    this.onLongPress,
    this.tooltip,
    this.tone = FabTone.primary,
    this.elevation = 3,
  }) : size = FabSize.large,
       label = null,
       extended = false;

  const FloatingActionButton.extended({
    super.key,
    required this.onPressed,
    required this.icon,
    required Widget this.label,
    this.extended = true,
    this.onLongPress,
    this.tooltip,
    this.tone = FabTone.primary,
    this.elevation = 3,
  }) : size = FabSize.extended;

  static const double smallSize = 40.0;
  static const double regularSize = 56.0;
  static const double circularSize = 64.0;
  static const double largeSize = 96.0;

  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final Widget icon;
  final Widget? label;
  final bool extended;
  final String? tooltip;
  final FabTone tone;
  final FabSize size;
  final double elevation;

  (Color fill, Color fg) _colorsOf(ColorScheme scheme) => switch (tone) {
    FabTone.primary => (scheme.primaryContainer, scheme.onPrimaryContainer),
    FabTone.secondary => (
      scheme.secondaryContainer,
      scheme.onSecondaryContainer,
    ),
    FabTone.tertiary => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
    FabTone.surface => (scheme.surfaceContainerHigh, scheme.primary),
  };

  double get _dimension => switch (size) {
    FabSize.small => smallSize,
    FabSize.regular || FabSize.extended => regularSize,
    FabSize.circular => circularSize,
    FabSize.large => largeSize,
  };

  double get _iconSize => switch (size) {
    FabSize.small => 20,
    FabSize.large => 36,
    _ => 24,
  };

  OutlinedBorder _shapeOf(BuildContext context) {
    if (size == FabSize.circular) {
      return const CircleBorder();
    }
    final radius = switch (size) {
      FabSize.small => M3Corner.md,
      FabSize.regular || FabSize.extended => M3Corner.lg,
      FabSize.large => M3Corner.xl,
      FabSize.circular => M3Corner.full,
    };
    return styleShape(context, radius);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final (fill, fg) = _colorsOf(scheme);
    final dim = _dimension;
    final shape = _shapeOf(context);
    final isExtended = size == FabSize.extended && label != null;
    final duration = context.motionDuration(M3Motion.defaultSpatialDuration);
    final curve = M3Motion.springCurve(
      M3Motion.defaultSpatial,
      M3Motion.defaultSpatialDuration,
    );

    Widget inner;
    if (isExtended) {
      inner = AnimatedSize(
        duration: duration,
        curve: curve,
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: extended ? 16 : 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconTheme.merge(
                data: IconThemeData(size: _iconSize, color: fg),
                child: icon,
              ),
              if (extended) ...[
                const SizedBox(width: 8),
                DefaultTextStyle(
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(color: fg),
                  child: label!,
                ),
              ],
            ],
          ),
        ),
      );
    } else {
      inner = Center(
        child: IconTheme.merge(
          data: IconThemeData(size: _iconSize, color: fg),
          child: icon,
        ),
      );
    }

    Widget button = Surface(
      color: Colors.transparent,
      shape: shape,
      elevation: elevation,
      shadowColor: scheme.shadow.withValues(
        alpha: scheme.brightness == Brightness.dark ? 0.45 : 0.25,
      ),
      child: PressSurface(
        fill: fill,
        shape: shape,
        foreground: fg,
        inkColor: fg,
        look: context.isM3 ? PressLook.ink : PressLook.tint,
        minimum: isExtended
            ? BoxConstraints(minWidth: dim, minHeight: dim)
            : BoxConstraints.tightFor(width: dim, height: dim),
        onPressed: onPressed,
        clipsChild: true,
        child: SizedBox(
          height: dim,
          width: isExtended ? null : dim,
          child: inner,
        ),
      ),
    );

    if (onLongPress != null) {
      button = GestureDetector(onLongPress: onLongPress, child: button);
    }
    if (tooltip != null && tooltip!.isNotEmpty) {
      button = Semantics(
        container: true,
        button: true,
        excludeSemantics: true,
        label: tooltip,
        onTap: onPressed,
        child: button,
      );
    }
    return button;
  }
}
