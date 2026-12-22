import 'package:flutter/widgets.dart';
import 'package:prism_ui/app_corners.dart';
import 'package:prism_ui/card_surface.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/motion.dart';
import 'package:prism_ui/press_surface.dart';
import 'package:prism_ui/shape.dart';
import 'package:prism_ui/surface.dart';
import 'package:prism_ui/typography.dart';
import 'package:prism_ui/ui_style.dart';

class SegmentedControl<T> extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
  });

  static const double _height = 44;
  static const double _inset = 4;

  final List<(T, String)> segments;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    if (context.isM3) {
      return ConnectedButtonGroup<T>(
        segments: segments,
        value: value,
        onChanged: onChanged,
      );
    }
    final colorScheme = context.colorScheme;
    final count = segments.length;
    final index = segments.indexWhere((segment) => segment.$1 == value);
    return Container(
      height: _height,
      padding: const EdgeInsets.all(_inset),
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.full,
      ),
      child: Stack(
        children: [
          if (index >= 0)
            AnimatedAlign(
              duration: context.motionDuration(
                const Duration(milliseconds: 250),
              ),
              curve: Curves.easeOutCubic,
              alignment: AlignmentDirectional(
                count == 1 ? 0 : index * 2 / (count - 1) - 1,
                0,
              ),
              child: FractionallySizedBox(
                widthFactor: 1 / count,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: colorScheme.primary,
                    shape: AppShape.full,
                  ),
                ),
              ),
            ),
          Row(
            children: [
              for (final (option, label) in segments)
                Expanded(
                  child: PressSurface(
                    fill: const Color(0x00000000),
                    shape: AppShape.full,
                    look: option == value ? PressLook.none : PressLook.ink,
                    ringStandsOff: option == value,
                    selected: option == value,
                    childFills: true,
                    // A null onPressed would unfocus the selected segment.
                    onPressed: option == value
                        ? () {}
                        : () => onChanged(option),
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: context.motionDuration(
                          const Duration(milliseconds: 200),
                        ),
                        style: AppTextStyle.subheadline
                            .of(context, emphasized: option == value)
                            .copyWith(
                              color: option == value
                                  ? colorScheme.onPrimary
                                  : colorScheme.onSurfaceVariant,
                            ),
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Material 3 Expressive Connected Button Group：
/// 2dp 透明缝隙，选中项弹性形变为全胶囊 `secondaryContainer` + 勾选图标，
/// 未选项使用 8dp 内角 / 16dp 外角与 `surfaceContainerHigh` 填充。
class ConnectedButtonGroup<T> extends StatelessWidget {
  const ConnectedButtonGroup({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.showCheckIcon = true,
    this.height = 44.0,
  });

  final List<(T, String)> segments;
  final T value;
  final ValueChanged<T> onChanged;
  final bool showCheckIcon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final count = segments.length;
    final duration = context.motionDuration(M3Motion.fastSpatialDuration);
    final curve = M3Motion.springCurve(
      M3Motion.fastSpatial,
      M3Motion.fastSpatialDuration,
    );
    final outer = context.corner(M3Corner.lg);
    final inner = context.corner(M3Corner.sm);

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = count > 0
            ? (constraints.maxWidth - (count - 1) * 2) / count
            : 0.0;
        final canShowCheck = showCheckIcon && itemWidth >= 72;
        return SizedBox(
          height: height,
          child: Row(
            children: [
              for (var i = 0; i < count; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final (option, label) = segments[i];
                      final selected = option == value;
                      final isFirst = i == 0;
                      final isLast = i == count - 1;
                      final radius = selected
                          ? BorderRadius.circular(M3Corner.full)
                          : BorderRadius.horizontal(
                              left: Radius.circular(isFirst ? outer : inner),
                              right: Radius.circular(isLast ? outer : inner),
                            );
                      return AnimatedContainer(
                        duration: duration,
                        curve: curve,
                        decoration: ShapeDecoration(
                          color: selected
                              ? scheme.secondaryContainer
                              : scheme.surfaceContainerHigh,
                          shape: RoundedRectangleBorder(borderRadius: radius),
                        ),
                        child: PressSurface(
                          fill: const Color(0x00000000),
                          shape: RoundedRectangleBorder(borderRadius: radius),
                          look: PressLook.ink,
                          inkColor: selected
                              ? scheme.onSecondaryContainer
                              : scheme.onSurface,
                          selected: selected,
                          childFills: true,
                          onPressed: () => onChanged(option),
                          child: Center(
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: canShowCheck ? 8 : 4,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (canShowCheck && selected) ...[
                                    GlyphIcon(
                                      Glyphs.check,
                                      size: 16,
                                      color: scheme.onSecondaryContainer,
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Flexible(
                                    child: Text(
                                      label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyle.footnote
                                          .of(context, emphasized: selected)
                                          .copyWith(
                                            color: selected
                                                ? scheme.onSecondaryContainer
                                                : scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
