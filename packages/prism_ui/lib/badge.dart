import 'package:flutter/widgets.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/shape.dart';
import 'package:prism_ui/typography.dart';

/// Material 3 徽章：无计数时为 6dp 红点，带数字或标签时为 16dp 高胶囊。
class Badge extends StatelessWidget {
  const Badge({
    super.key,
    this.count,
    this.label,
    this.visible = true,
    this.backgroundColor,
    this.textColor,
    this.maxCount = 99,
    this.child,
  });

  final int? count;
  final String? label;
  final bool visible;
  final Color? backgroundColor;
  final Color? textColor;
  final int maxCount;
  final Widget? child;

  String? get _text {
    if (label != null && label!.isNotEmpty) return label;
    final c = count;
    if (c == null || c <= 0) return null;
    return c > maxCount ? '$maxCount+' : '$c';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final bg = backgroundColor ?? scheme.error;
    final fg = textColor ?? scheme.onError;
    final text = _text;
    final showBadge = visible && (label != null || count == null || count! > 0);
    final badge = !showBadge
        ? const SizedBox.shrink()
        : text == null
        ? DecoratedBox(
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            child: const SizedBox.square(dimension: 6),
          )
        : Container(
            height: 16,
            constraints: const BoxConstraints(minWidth: 16),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: bg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(M3Corner.full),
              ),
            ),
            child: Text(
              text,
              maxLines: 1,
              style: AppTextStyle.caption2
                  .of(context, emphasized: true)
                  .copyWith(color: fg, height: 1.0, fontSize: 10),
            ),
          );

    if (child == null) return badge;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child!,
        if (showBadge)
          PositionedDirectional(
            top: text == null ? -1 : -4,
            end: text == null ? -1 : -6,
            child: badge,
          ),
      ],
    );
  }
}
