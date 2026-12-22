import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/button.dart';
import 'package:prism_ui/card.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/measure.dart';
import 'package:prism_ui/motion.dart';
import 'package:prism_ui/press_surface.dart';
import 'package:prism_ui/shape.dart';
import 'package:prism_ui/surface.dart';
import 'package:prism_ui/typography.dart';

class Chip extends StatelessWidget {
  final String label;
  final VoidCallback? onDeleted;

  final VoidCallback? onPressed;
  final bool selected;

  const Chip({
    super.key,
    required this.label,
    this.onDeleted,
    this.onPressed,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final deletable = onDeleted != null;
    final filled = selected && !deletable;
    return SizedBox(
      height: TonalButtonSize.section.button,
      child: Card(
        shape: AppShape.full,
        isSelected: filled,
        fillsSelection: true,
        inert: !deletable && onPressed == null,
        padding: EdgeInsets.only(left: 16, right: deletable ? 12 : 16),
        onPressed: onDeleted ?? onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.subheadline
                    .of(context, emphasized: true)
                    .copyWith(
                      color: filled
                          ? colorScheme.onPrimary
                          : colorScheme.onSurface,
                    ),
              ),
            ),
            if (deletable)
              GlyphIcon(
                Glyphs.close,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

class TonalChip extends StatelessWidget {
  final String label;
  final Color color;
  final Color foregroundColor;
  final VoidCallback? onPressed;

  const TonalChip({
    super.key,
    required this.label,
    required this.color,
    required this.foregroundColor,
    this.onPressed,
  });

  static const _padding = EdgeInsets.symmetric(horizontal: 6, vertical: 1);

  static double widthOf(BuildContext context, String label) =>
      chipLabelWidth(context, label) + _padding.horizontal;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyle.caption1
        .of(context, emphasized: true)
        .copyWith(color: foregroundColor);
    final content = Padding(
      padding: _padding,
      child: _CapCentered(
        fontSize: style.fontSize!,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
    );
    final onPressed = this.onPressed;
    if (onPressed == null) {
      return DecoratedBox(
        decoration: ShapeDecoration(color: color, shape: AppShape.sm),
        child: content,
      );
    }
    return PressSurface(
      fill: color,
      shape: AppShape.sm,
      inkColor: foregroundColor,
      childFills: true,
      onPressed: onPressed,
      child: content,
    );
  }
}

/// A font's ascent outweighs its descent, so a centered line box sits low.
class _CapCentered extends SingleChildRenderObjectWidget {
  static const _capHeightPerEm = 0.7;

  final double fontSize;

  const _CapCentered({required this.fontSize, required super.child});

  double _capHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(fontSize) * _capHeightPerEm;

  @override
  _RenderCapCentered createRenderObject(BuildContext context) =>
      _RenderCapCentered(_capHeight(context));

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCapCentered renderObject,
  ) {
    renderObject.capHeight = _capHeight(context);
  }
}

class _RenderCapCentered extends RenderShiftedBox {
  _RenderCapCentered(this._capHeight) : super(null);

  double _capHeight;

  set capHeight(double value) {
    if (_capHeight == value) {
      return;
    }
    _capHeight = value;
    markNeedsLayout();
  }

  double _shift(Size size, double alphabeticBaseline) =>
      (size.height + _capHeight) / 2 - alphabeticBaseline;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      child?.getDryLayout(constraints) ?? constraints.smallest;

  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final child = this.child;
    if (child == null) {
      return null;
    }
    final alphabetic = child.getDryBaseline(
      constraints,
      TextBaseline.alphabetic,
    );
    final result = child.getDryBaseline(constraints, baseline);
    if (alphabetic == null || result == null) {
      return null;
    }
    return result + _shift(child.getDryLayout(constraints), alphabetic);
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints, parentUsesSize: true);
    size = child.size;
    final baseline = child.getDistanceToBaseline(TextBaseline.alphabetic)!;
    (child.parentData! as BoxParentData).offset = Offset(
      0,
      _shift(size, baseline),
    );
  }
}

double chipLabelWidth(BuildContext context, String label) =>
    MeasureScope.of(context)
        .computeTextSize(
          Text(
            label,
            style: AppTextStyle.caption1.of(context, emphasized: true),
          ),
        )
        .width;

class MetaChip extends StatelessWidget {
  final String label;

  const MetaChip({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.sm,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.caption2
              .of(context, emphasized: true)
              .copyWith(color: colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

/// M3 通用 Assist / Filter / Input / Suggestion Chip（32dp 高、8dp 圆角、选中形变为胶囊）。
class _M3ChipBase extends StatelessWidget {
  const _M3ChipBase({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.leading,
    this.trailing,
    this.showCheckmark = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;
  final Widget? leading;
  final Widget? trailing;
  final bool showCheckmark;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final radius = selected ? M3Corner.full : M3Corner.sm;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    final fill = selected
        ? scheme.secondaryContainer
        : scheme.surfaceContainerLow.withValues(
            alpha: scheme.surfaceContainerLow.a,
          );
    final fg = selected ? scheme.onSecondaryContainer : scheme.onSurface;
    final side = selected
        ? BorderSide.none
        : BorderSide(color: scheme.outlineVariant);

    return AnimatedContainer(
      duration: context.motionDuration(M3Motion.fastSpatialDuration),
      curve: M3Motion.springCurve(
        M3Motion.fastSpatial,
        M3Motion.fastSpatialDuration,
      ),
      height: 32,
      decoration: ShapeDecoration(
        color: fill,
        shape: shape.copyWith(side: side),
      ),
      child: PressSurface(
        fill: const Color(0x00000000),
        shape: shape,
        foreground: fg,
        inkColor: fg,
        selected: selected,
        onPressed: onPressed,
        padding: EdgeInsets.only(
          left: (leading != null || (selected && showCheckmark)) ? 8 : 12,
          right: trailing != null ? 8 : 12,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected && showCheckmark) ...[
              GlyphIcon(Glyphs.check, size: 16, color: fg),
              const SizedBox(width: 6),
            ] else if (leading != null) ...[
              IconTheme.merge(
                data: IconThemeData(size: 16, color: scheme.primary),
                child: leading!,
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(color: fg, fontSize: 13),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 4),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

class AssistChip extends StatelessWidget {
  const AssistChip({
    super.key,
    required this.label,
    this.avatar,
    this.onPressed,
  });

  final String label;
  final Widget? avatar;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _M3ChipBase(
    label: label,
    selected: false,
    leading: avatar,
    onPressed: onPressed,
  );
}

class FilterChip extends StatelessWidget {
  const FilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.showCheckmark = true,
    this.avatar,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final bool showCheckmark;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) => _M3ChipBase(
    label: label,
    selected: selected,
    showCheckmark: showCheckmark,
    leading: avatar,
    onPressed: onSelected == null ? null : () => onSelected!(!selected),
  );
}

class InputChip extends StatelessWidget {
  const InputChip({
    super.key,
    required this.label,
    this.selected = false,
    this.avatar,
    this.onPressed,
    this.onDeleted,
  });

  final String label;
  final bool selected;
  final Widget? avatar;
  final VoidCallback? onPressed;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) => _M3ChipBase(
    label: label,
    selected: selected,
    leading: avatar,
    trailing: onDeleted == null
        ? null
        : GestureDetector(
            onTap: onDeleted,
            child: GlyphIcon(
              Glyphs.close,
              size: 15,
              color: context.colorScheme.onSurfaceVariant,
            ),
          ),
    onPressed: onPressed ?? onDeleted,
  );
}

class SuggestionChip extends StatelessWidget {
  const SuggestionChip({
    super.key,
    required this.label,
    this.avatar,
    this.onPressed,
  });

  final String label;
  final Widget? avatar;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => _M3ChipBase(
    label: label,
    selected: false,
    leading: avatar,
    onPressed: onPressed,
  );
}
