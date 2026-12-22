import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/badge.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/divider.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/l10n.dart';
import 'package:prism_ui/press_region.dart';
import 'package:prism_ui/scroll_behavior.dart';
import 'package:prism_ui/shape.dart';
import 'package:prism_ui/surface.dart';
import 'package:prism_ui/theme_data.dart';
import 'package:prism_ui/tooltip.dart';
import 'package:prism_ui/typography.dart';
import 'package:prism_ui/ui_style.dart';

/// The sidebar's width with its labels hidden (Prism).
const double railCompactWidth = 48.0;

/// The sidebar's width with its labels showing (Prism).
const double railExpandedWidth = 220.0;

/// Material 3 NavigationRail standard compact width.
const double m3RailCompactWidth = 80.0;

/// Material 3 Standard NavigationDrawer width.
const double m3RailExpandedWidth = 256.0;

/// Material 3 Desktop NavigationDrawer width.
const double m3RailDesktopExpandedWidth = 280.0;
const _itemSize = 40.0;
const _itemGap = 4.0;
const _toggleGap = 8.0;
const _verticalInset = 4.0;
const _maxSideInset = 12.0;
const _iconSize = 24.0;
const _labelGap = 12.0;
const _indicatorWidth = 3.0;
const _indicatorHeight = 16.0;
const _expandDuration = Duration(milliseconds: 250);
const _indicatorDuration = Duration(milliseconds: 320);
final _itemShape = AppShape.all(10);

class SidebarDestination {
  const SidebarDestination({
    required this.glyph,
    required this.label,
    this.icon,
    this.badgeCount = 0,
  });

  final Glyph glyph;
  final String label;

  /// Replaces [glyph] with a widget of its own, such as an avatar.
  final Widget? icon;
  final int badgeCount;
}

/// Where the sidebar cannot widen in place, [onToggle] is null and the toggle
/// opens the expanded pane over the content instead.
///
/// [windowControls] is the area native window buttons cover at the top start
/// corner; the pane keeps it clear and never gets narrower than it.
class NavigationSidebar extends StatefulWidget {
  const NavigationSidebar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.expanded,
    required this.onSelected,
    this.onToggle,
    this.windowControls = Size.zero,
    this.fab,
    this.expandedWidth,
  });

  final List<SidebarDestination> destinations;
  final int selectedIndex;
  final bool expanded;
  final ValueChanged<int> onSelected;
  final VoidCallback? onToggle;
  final Size windowControls;

  /// M3 NavigationRail 顶部 FAB 槽位（Prism 模式忽略）。
  final Widget? fab;

  /// M3 展开态宽度覆盖（默认平板 256dp / 桌面 280dp）。
  final double? expandedWidth;

  @override
  State<NavigationSidebar> createState() => _NavigationSidebarState();
}

class _NavigationSidebarState extends State<NavigationSidebar>
    with SingleTickerProviderStateMixin {
  final _overlayController = OverlayPortalController();
  late final AnimationController _overlayExpansion = AnimationController(
    vsync: this,
    duration: _expandDuration,
  );
  late final CurvedAnimation _overlayProgress = CurvedAnimation(
    parent: _overlayExpansion,
    curve: Easing.standard,
  );

  @override
  void didUpdateWidget(covariant NavigationSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onToggle != null && _overlayController.isShowing) {
      _overlayExpansion.value = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _hideIfDismissed());
    }
  }

  void _handleToggle() {
    final onToggle = widget.onToggle;
    if (onToggle != null) {
      onToggle();
    } else if (_overlayExpansion.isForwardOrCompleted) {
      _closeOverlay();
    } else {
      _overlayController.show();
      _overlayExpansion.forward();
    }
  }

  void _closeOverlay() {
    _overlayExpansion.reverse().whenCompleteOrCancel(_hideIfDismissed);
  }

  void _hideIfDismissed() {
    if (mounted && _overlayExpansion.isDismissed) {
      _overlayController.hide();
    }
  }

  @override
  void dispose() {
    _overlayProgress.dispose();
    _overlayExpansion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final safePadding = MediaQuery.paddingOf(context);
    final isM3 = context.isM3;
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _overlayController,
      overlayChildBuilder: (context, info) {
        return _SidebarOverlay(
          anchor: MatrixUtils.transformRect(
            info.childPaintTransform,
            Offset.zero & info.childSize,
          ),
          overlayWidth: info.overlaySize.width,
          progress: _overlayProgress,
          onDismiss: _closeOverlay,
          builder: (progress) => Padding(
            padding: safePadding,
            child: isM3
                ? _M3SidebarPane(
                    progress: progress,
                    windowControls: widget.windowControls,
                    expanded: true,
                    expandedWidth: widget.expandedWidth ?? m3RailExpandedWidth,
                    destinations: widget.destinations,
                    selectedIndex: widget.selectedIndex,
                    onSelected: (index) {
                      widget.onSelected(index);
                      _closeOverlay();
                    },
                    onToggle: _closeOverlay,
                    fab: widget.fab,
                  )
                : _SidebarPane(
                    progress: progress,
                    windowControls: widget.windowControls,
                    expanded: true,
                    destinations: widget.destinations,
                    selectedIndex: widget.selectedIndex,
                    onSelected: (index) {
                      widget.onSelected(index);
                      _closeOverlay();
                    },
                    onToggle: _closeOverlay,
                  ),
          ),
        );
      },
      child: isM3
          ? ColoredBox(
              color: context.colorScheme.surfaceContainer,
              child: SafeArea(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: widget.expanded ? 1.0 : 0.0),
                  duration: context.motionDuration(_expandDuration),
                  curve: Easing.standard,
                  builder: (context, progress, _) => _M3SidebarPane(
                    progress: progress,
                    windowControls: widget.windowControls,
                    expanded: widget.expanded,
                    expandedWidth: widget.expandedWidth ?? m3RailExpandedWidth,
                    destinations: widget.destinations,
                    selectedIndex: widget.selectedIndex,
                    onSelected: widget.onSelected,
                    onToggle: _handleToggle,
                    fab: widget.fab,
                  ),
                ),
              ),
            )
          : SafeArea(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: widget.expanded ? 1.0 : 0.0),
                duration: _expandDuration,
                curve: Easing.standard,
                builder: (context, progress, _) => _SidebarPane(
                  progress: progress,
                  windowControls: widget.windowControls,
                  expanded: widget.expanded,
                  destinations: widget.destinations,
                  selectedIndex: widget.selectedIndex,
                  onSelected: widget.onSelected,
                  onToggle: _handleToggle,
                ),
              ),
            ),
    );
  }
}

class _SidebarOverlay extends StatelessWidget {
  const _SidebarOverlay({
    required this.anchor,
    required this.overlayWidth,
    required this.progress,
    required this.onDismiss,
    required this.builder,
  });

  final Rect anchor;
  final double overlayWidth;
  final Animation<double> progress;
  final VoidCallback onDismiss;
  final Widget Function(double progress) builder;

  @override
  Widget build(BuildContext context) {
    final isLtr = Directionality.of(context) == TextDirection.ltr;
    final colorScheme = context.colorScheme;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
          ),
        ),
        Positioned(
          left: isLtr ? anchor.left : null,
          right: isLtr ? null : overlayWidth - anchor.right,
          top: anchor.top,
          height: anchor.height,
          child: Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
            },
            child: Actions(
              actions: {
                DismissIntent: CallbackAction<DismissIntent>(
                  onInvoke: (_) {
                    onDismiss();
                    return null;
                  },
                ),
              },
              child: FocusScope(
                autofocus: true,
                child: Surface(
                  color: colorScheme.chromeSurface,
                  shape: BorderDirectional(
                    end: Divider.createBorderSide(context),
                  ),
                  elevation: 8,
                  shadowColor: colorScheme.shadow,
                  child: AnimatedBuilder(
                    animation: progress,
                    builder: (_, _) => builder(progress.value),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SidebarColors {
  _SidebarColors(ColorScheme scheme)
    : selectedFill = scheme.onSurface.withValues(alpha: 0.08),
      label = scheme.onSurface,
      icon = scheme.onSurfaceVariant,
      indicator = scheme.primary,
      overlay = WidgetStateProperty.fromMap({
        WidgetState.pressed: scheme.onSurface.withValues(alpha: 0.06),
        WidgetState.focused: scheme.onSurface.withValues(alpha: 0.1),
        WidgetState.hovered: scheme.onSurface.withValues(alpha: 0.04),
        WidgetState.any: Colors.transparent,
      });

  final Color selectedFill;
  final Color label;
  final Color icon;
  final Color indicator;
  final WidgetStateProperty<Color> overlay;
}

class _SidebarPane extends StatelessWidget {
  const _SidebarPane({
    required this.progress,
    required this.windowControls,
    required this.expanded,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.onToggle,
  });

  final double progress;
  final Size windowControls;
  final bool expanded;
  final List<SidebarDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = _SidebarColors(context.colorScheme);
    final fontSize = AppTextStyle.subheadline.size;
    final labelOpacity = ((progress - 0.4) / 0.6).clamp(0.0, 1.0);
    final compactWidth = math.max(railCompactWidth, windowControls.width);
    final sideInset = math.min(_maxSideInset, (compactWidth - _itemSize) / 2);
    final itemWidth = compactWidth - sideInset * 2;
    final iconInset = (itemWidth - _iconSize) / 2;
    final itemHeight =
        _itemSize + MediaQuery.textScalerOf(context).scale(fontSize) - fontSize;
    final rowWidth = railExpandedWidth - sideInset * 2;
    final labelStyle = AppTextStyle.subheadline
        .of(context)
        .copyWith(color: colors.label);
    final labelWidth = rowWidth - iconInset - _iconSize - _labelGap * 2;
    String rowTooltip(String label) =>
        expanded &&
            progress == 1 &&
            _fitsOneLine(context, label, labelStyle, labelWidth)
        ? ''
        : label;
    return SizedBox(
      width: lerpDouble(compactWidth, railExpandedWidth, progress),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: windowControls.height + _verticalInset),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _SidebarButton(
              colors: colors,
              height: itemHeight,
              sideInset: sideInset,
              tooltip: expanded
                  ? UiLocalizations.of(context).showLess
                  : UiLocalizations.of(context).showMore,
              tooltipIsLabel: true,
              onTap: onToggle,
              child: SizedBox(
                width: itemWidth,
                child: Center(child: GlyphIcon(Glyphs.sidebar(progress))),
              ),
            ),
          ),
          const SizedBox(height: _toggleGap),
          Expanded(
            child: ScrollConfiguration(
              behavior: const HiddenBarScrollBehavior(),
              child: SingleChildScrollView(
                child: Stack(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, destination) in destinations.indexed)
                          _SidebarButton(
                            key: ValueKey(destination.label),
                            colors: colors,
                            height: itemHeight,
                            sideInset: sideInset,
                            selected: index == selectedIndex,
                            tooltip: rowTooltip(destination.label),
                            onTap: () => onSelected(index),
                            child: _DestinationRow(
                              destination: destination,
                              selected: index == selectedIndex,
                              width: rowWidth,
                              iconInset: iconInset,
                              style: labelStyle,
                              labelOpacity: labelOpacity,
                            ),
                          ),
                      ],
                    ),
                    if (selectedIndex < destinations.length)
                      _SelectionIndicator(
                        color: colors.indicator,
                        index: selectedIndex,
                        start: sideInset,
                        stride: itemHeight + _itemGap,
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: _verticalInset),
        ],
      ),
    );
  }
}

class _SidebarButton extends StatelessWidget {
  const _SidebarButton({
    super.key,
    required this.colors,
    required this.height,
    required this.sideInset,
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.selected,
    this.tooltipIsLabel = false,
  });

  final _SidebarColors colors;
  final double height;
  final double sideInset;
  final bool? selected;
  final String tooltip;
  final bool tooltipIsLabel;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: sideInset,
        vertical: _itemGap / 2,
      ),
      child: Semantics(
        container: true,
        button: true,
        selected: selected,
        child: FocusRing(
          shape: _itemShape,
          child: PressRegion(
            onTap: onTap,
            shape: _itemShape,
            fill: selected == true ? colors.selectedFill : null,
            overlay: colors.overlay,
            mouseCursor: SystemMouseCursors.basic,
            child: Tooltip(
              message: tooltip,
              excludeFromSemantics: !tooltipIsLabel,
              child: IconTheme.merge(
                data: IconThemeData(size: _iconSize, color: colors.icon),
                child: SizedBox(height: height, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Which sidebar row a point in the pane's own box lands on, or -1 outside.
///
/// A host adds a double-tap or a long-press on top of the sidebar's own tap
/// handling through this, rather than copying the row metrics. The pane keeps
/// the [safeArea] its host sits in, then the window's [windowControls], the
/// toggle row and its gap, and the rows one stride apart below them.
int railIndexAt(
  Offset local, {
  required int count,
  required double paneWidth,
  TextScaler textScaler = TextScaler.noScaling,
  Size windowControls = Size.zero,
  EdgeInsets safeArea = EdgeInsets.zero,
  UiStyle uiStyle = UiStyle.prism,
  bool hasFab = false,
}) {
  if (count <= 0 || paneWidth <= 0) {
    return -1;
  }
  if (uiStyle == UiStyle.material3) {
    final left = safeArea.left + 8.0;
    final right = paneWidth - safeArea.right - 8.0;
    if (local.dx < left || local.dx > right) {
      return -1;
    }
    const headerHeight = 48.0 + 12.0; // toggle + gap
    final fabBlock = hasFab ? 56.0 + 12.0 : 0.0;
    final listTop = safeArea.top + windowControls.height + 8.0 + headerHeight + fabBlock;
    final y = local.dy - listTop;
    if (y < 0) return -1;
    final stride = paneWidth > 140 ? 56.0 : 56.0 + 4.0;
    final index = (y / stride).floor();
    return index >= 0 && index < count ? index : -1;
  }
  final fontSize = AppTextStyle.subheadline.size;
  final itemHeight = _itemSize + textScaler.scale(fontSize) - fontSize;
  final compactWidth = math.max(railCompactWidth, windowControls.width);
  final sideInset = math.min(_maxSideInset, (compactWidth - _itemSize) / 2);
  final left = safeArea.left + sideInset;
  final right = paneWidth - safeArea.right - sideInset;
  if (local.dx < left || local.dx > right) {
    return -1;
  }
  final listTop =
      safeArea.top +
      windowControls.height +
      _verticalInset +
      (itemHeight + _itemGap) +
      _toggleGap;
  final y = local.dy - listTop;
  if (y < 0) {
    return -1;
  }
  final index = (y / (itemHeight + _itemGap)).floor();
  if (index < 0 || index >= count) {
    return -1;
  }
  return index;
}

/// Material 3 标准 `NavigationRail`（80dp，含顶部 FAB 槽位与 56×32 胶囊指示器）
/// ↔ `NavigationDrawer`（256dp / 桌面 280dp，整行全胶囊与右端未读计数徽章）。
class _M3SidebarPane extends StatelessWidget {
  const _M3SidebarPane({
    required this.progress,
    required this.windowControls,
    required this.expanded,
    required this.expandedWidth,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.onToggle,
    this.fab,
  });

  final double progress;
  final Size windowControls;
  final bool expanded;
  final double expandedWidth;
  final List<SidebarDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onToggle;
  final Widget? fab;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final compactWidth = math.max(m3RailCompactWidth, windowControls.width);
    final width = lerpDouble(compactWidth, expandedWidth, progress)!;
    final showDrawer = progress >= 0.45;
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: showDrawer
            ? CrossAxisAlignment.stretch
            : CrossAxisAlignment.center,
        children: [
          SizedBox(height: windowControls.height + 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(
              alignment: showDrawer
                  ? AlignmentDirectional.centerStart
                  : Alignment.center,
              child: PressRegion(
                onTap: onToggle,
                shape: const CircleBorder(),
                child: Tooltip(
                  message: expanded
                      ? UiLocalizations.of(context).showLess
                      : UiLocalizations.of(context).showMore,
                  child: SizedBox.square(
                    dimension: 48,
                    child: Center(
                      child: GlyphIcon(
                        Glyphs.sidebar(progress),
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (fab != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(
                alignment: showDrawer
                    ? AlignmentDirectional.centerStart
                    : Alignment.center,
                child: SizedBox.square(dimension: 56, child: fab),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Expanded(
            child: ScrollConfiguration(
              behavior: const HiddenBarScrollBehavior(),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: showDrawer
                      ? CrossAxisAlignment.stretch
                      : CrossAxisAlignment.center,
                  children: [
                    for (final (index, dest) in destinations.indexed)
                      if (showDrawer)
                        _M3DrawerItem(
                          key: ValueKey('m3-drawer-${dest.label}'),
                          destination: dest,
                          selected: index == selectedIndex,
                          onTap: () => onSelected(index),
                        )
                      else
                        _M3RailItem(
                          key: ValueKey('m3-rail-${dest.label}'),
                          destination: dest,
                          selected: index == selectedIndex,
                          onTap: () => onSelected(index),
                        ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _M3RailItem extends StatelessWidget {
  const _M3RailItem({
    super.key,
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final SidebarDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final fg = selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    final iconWidget = destination.icon ??
        AnimatedGlyph(glyph: destination.glyph, filled: selected);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Semantics(
        container: true,
        button: true,
        excludeSemantics: true,
        selected: selected,
        label: destination.label,
        onTap: onTap,
        child: PressRegion(
          onTap: onTap,
          child: SizedBox(
            width: 72,
            height: 56,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 56,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: selected
                        ? scheme.secondaryContainer
                        : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(M3Corner.full),
                    ),
                  ),
                  child: Badge(
                    count: destination.badgeCount > 0
                        ? destination.badgeCount
                        : null,
                    visible: destination.badgeCount > 0,
                    child: IconTheme.merge(
                      data: IconThemeData(size: 22, color: fg),
                      child: iconWidget,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  destination.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1
                      .of(context, emphasized: selected)
                      .copyWith(
                        color: selected
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _M3DrawerItem extends StatelessWidget {
  const _M3DrawerItem({
    super.key,
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final SidebarDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final fg = selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    final iconWidget = destination.icon ??
        AnimatedGlyph(glyph: destination.glyph, filled: selected);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Semantics(
        container: true,
        button: true,
        excludeSemantics: true,
        selected: selected,
        label: destination.label,
        onTap: onTap,
        child: PressRegion(
          onTap: onTap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(M3Corner.full),
          ),
          fill: selected ? scheme.secondaryContainer : null,
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  IconTheme.merge(
                    data: IconThemeData(size: 24, color: fg),
                    child: iconWidget,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      destination.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.footnote
                          .of(context, emphasized: selected)
                          .copyWith(
                            color: selected
                                ? scheme.onSecondaryContainer
                                : scheme.onSurface,
                          ),
                    ),
                  ),
                  if (destination.badgeCount > 0)
                    Badge(count: destination.badgeCount),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

bool _fitsOneLine(
  BuildContext context,
  String text,
  TextStyle? style,
  double width,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: 1,
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
  )..layout(maxWidth: width);
  final fits = !painter.didExceedMaxLines;
  painter.dispose();
  return fits;
}

/// The row lays out at the expanded width whatever the pane's current width,
/// so the label is clipped rather than reflowed while the pane animates.
class _DestinationRow extends StatelessWidget {
  const _DestinationRow({
    required this.destination,
    required this.selected,
    required this.width,
    required this.iconInset,
    required this.style,
    required this.labelOpacity,
  });

  final SidebarDestination destination;
  final bool selected;
  final double width;
  final double iconInset;
  final TextStyle? style;
  final double labelOpacity;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: OverflowBox(
        alignment: AlignmentDirectional.centerStart,
        minWidth: width,
        maxWidth: width,
        child: Row(
          children: [
            SizedBox(width: iconInset),
            destination.icon ??
                AnimatedGlyph(glyph: destination.glyph, filled: selected),
            const SizedBox(width: _labelGap),
            Expanded(
              child: Opacity(
                opacity: labelOpacity,
                alwaysIncludeSemantics: true,
                child: Text(
                  destination.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ),
            const SizedBox(width: _labelGap),
          ],
        ),
      ),
    );
  }
}

/// The indicator moves by stretching toward the new row before its trailing
/// edge catches up, rather than sliding at a fixed size.
class _SelectionIndicator extends StatefulWidget {
  const _SelectionIndicator({
    required this.color,
    required this.index,
    required this.start,
    required this.stride,
  });

  final Color color;
  final int index;
  final double start;
  final double stride;

  @override
  State<_SelectionIndicator> createState() => _SelectionIndicatorState();
}

class _SelectionIndicatorState extends State<_SelectionIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _indicatorDuration,
    value: 1,
  );
  late int _from = widget.index;

  @override
  void didUpdateWidget(covariant _SelectionIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _from = oldWidget.index;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _topOf(int index) =>
      index * widget.stride + (widget.stride - _indicatorHeight) / 2;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final from = _topOf(_from);
        final to = _topOf(widget.index);
        final lead = Curves.easeOutCubic.transform(math.min(1, t / 0.6));
        final trail = Curves.easeInOutCubic.transform(
          math.max(0, (t - 0.35) / 0.65),
        );
        final (top, bottom) = to >= from
            ? (lerpDouble(from, to, trail)!, lerpDouble(from, to, lead)!)
            : (lerpDouble(from, to, lead)!, lerpDouble(from, to, trail)!);
        return PositionedDirectional(
          start: widget.start,
          top: top,
          width: _indicatorWidth,
          height: bottom - top + _indicatorHeight,
          child: child!,
        );
      },
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: widget.color,
            shape: AppShape.full,
          ),
        ),
      ),
    );
  }
}
