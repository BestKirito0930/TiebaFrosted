import 'package:flutter/widgets.dart';
import 'package:prism_ui/badge.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/motion.dart';
import 'package:prism_ui/press_region.dart';
import 'package:prism_ui/shape.dart';
import 'package:prism_ui/surface.dart';
import 'package:prism_ui/typography.dart';
import 'package:prism_ui/ui_style.dart';

const double m3FixedBarHeight = 76.0;

class NavigationDestination {
  const NavigationDestination({
    required this.icon,
    required this.label,
    this.glyph,
    this.badgeCount = 0,
  });

  final Widget icon;
  final String label;
  final Glyph? glyph;
  final int badgeCount;
}

/// 计算 M3 贴底标准导航栏实际占据的底部空间（供列表底部避让）。
double m3NavigationInsetOf(BuildContext context, {bool hasFab = false}) {
  final mq = MediaQuery.of(context);
  return m3FixedBarHeight + mq.padding.bottom + (hasFab ? 56.0 + 24.0 : 0.0);
}

/// M3 贴底标准导航栏的命中下标。
int m3FixedDockIndexAt(Offset local, int count, Size size) {
  if (count <= 0 || size.width <= 0 || local.dx < 0 || local.dx >= size.width) {
    return -1;
  }
  return (local.dx / (size.width / count)).floor().clamp(0, count - 1);
}

/// The bar a window's tabs stand on where the floating dock is turned off.
class NavigationBar extends StatelessWidget {
  const NavigationBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final List<NavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  static const _height = 80.0;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final isM3 = context.isM3;
    final bg = isM3
        ? colorScheme.surfaceContainer
        : SurfaceLevel.floatingOf(colorScheme).colorOf(colorScheme);
    final side = isM3 && bg.a < 0.999
        ? Border(
            top: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.25),
            ),
          )
        : null;
    return Surface(
      color: bg,
      shape: side,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: isM3 ? m3FixedBarHeight : _height,
          child: Row(
            children: [
              for (final (index, destination) in destinations.indexed)
                Expanded(
                  child: _Destination(
                    destination: destination,
                    selected: index == selectedIndex,
                    onTap: () => onDestinationSelected(index),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final NavigationDestination destination;
  final bool selected;
  final VoidCallback onTap;

  static const _indicator = Size(64, 32);
  static const _motion = Duration(milliseconds: 500);

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final isM3 = context.isM3;
    final floating = SurfaceLevel.floatingOf(colorScheme);
    final indicatorColor = isM3
        ? colorScheme.secondaryContainer
        : floating.next.colorOf(colorScheme);
    final iconColor = selected
        ? (isM3 ? colorScheme.onSecondaryContainer : colorScheme.primary)
        : colorScheme.onSurfaceVariant;
    final iconWidget = destination.glyph != null
        ? IconTheme.merge(
            data: IconThemeData(size: 24, color: iconColor),
            child: AnimatedGlyph(
              glyph: destination.glyph!,
              filled: selected,
            ),
          )
        : IconTheme.merge(
            data: IconThemeData(size: 24, color: iconColor),
            child: destination.icon,
          );
    return Semantics(
      button: true,
      selected: selected,
      container: true,
      child: PressRegion(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 4,
          children: [
            SizedBox.fromSize(
              size: _indicator,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: selected ? 1 : 0),
                    duration: context.motionDuration(
                      isM3 ? M3Motion.defaultSpatialDuration : _motion,
                    ),
                    curve: isM3
                        ? M3Motion.springCurve(
                            M3Motion.defaultSpatial,
                            M3Motion.defaultSpatialDuration,
                          )
                        : Curves.easeInOutCubicEmphasized,
                    builder: (context, t, _) => Opacity(
                      opacity: t.clamp(0.0, 1.0),
                      child: Transform.scale(
                        scaleX: t,
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            color: indicatorColor,
                            shape: isM3
                                ? RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      M3Corner.full,
                                    ),
                                  )
                                : AppShape.full,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                  Badge(
                    count: destination.badgeCount > 0
                        ? destination.badgeCount
                        : null,
                    visible: destination.badgeCount > 0,
                    child: iconWidget,
                  ),
                ],
              ),
            ),
            Text(
              destination.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption1
                  .of(context, emphasized: selected || !isM3)
                  .copyWith(
                    color: selected
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
