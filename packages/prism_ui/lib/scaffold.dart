import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/metrics.dart';
import 'package:prism_ui/models.dart';
import 'package:prism_ui/surface.dart';
import 'package:prism_ui/theme_data.dart';
import 'package:prism_ui/typography.dart';
import 'package:prism_ui/ui_style.dart';
import 'package:prism_ui/view_scope.dart';

import 'button.dart';
import 'common_button.dart';
import 'inherited.dart';
import 'loading.dart';
import 'sheet.dart';
import 'sheet_header.dart';
import 'bar_item_presence.dart';

class ScaffoldSurface {
  const ScaffoldSurface._({
    required this.provider,
    required this.isModal,
    required this.isCompact,
    required this.hasDragHandle,
  });

  factory ScaffoldSurface.of(BuildContext context) {
    final provider = SheetProvider.of(context);
    return ScaffoldSurface._(
      provider: provider,
      isModal: provider != null && provider.type != SheetType.page,
      isCompact: provider?.type.isCompact ?? false,
      hasDragHandle: provider?.type == SheetType.bottomSheet,
    );
  }

  final SheetProvider? provider;
  final bool isModal;
  final bool isCompact;
  final bool hasDragHandle;
}

/// 向顶栏传播当前 [PrismScaffold] 主滚动容器是否已滚离顶部（`offset > 2dp`），
/// 供 M3 TopAppBar 执行 Scrolled-Under Tonal 变色（`surface` ↔ `surfaceContainer`）。
class ScrolledUnderScope extends InheritedNotifier<ValueNotifier<bool>> {
  const ScrolledUnderScope({
    super.key,
    required ValueNotifier<bool> super.notifier,
    required super.child,
  });

  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ScrolledUnderScope>()
          ?.notifier
          ?.value ??
      false;
}

/// A page's or a sheet's layout, which knows nothing of what fills its slots.
class PrismScaffold extends StatefulWidget {
  const PrismScaffold({
    super.key,
    required this.bar,
    required this.body,
    this.headerListenable,
    this.headerBuilder,
    this.foot,
    this.footHidden = false,
    this.footInset = 0,
    this.footActions,
    this.floatingActionButton,
    this.backgroundColor,
    this.resizeToAvoidBottomInset,
  });

  final PreferredSizeWidget bar;
  final Widget body;

  final Listenable? headerListenable;

  /// Under the bar, which the body then no longer runs under; null for none.
  final Widget? Function(BuildContext context)? headerBuilder;
  final Widget? foot;

  /// Takes [foot] out of sight without moving the body in the tree.
  final bool footHidden;

  final double footInset;

  final Widget? footActions;

  /// 独立悬浮操作按钮（自动避让底栏与软键盘 `viewInsets.bottom`）。
  final Widget? floatingActionButton;
  final Color? backgroundColor;
  final bool? resizeToAvoidBottomInset;

  static final _noChange = Listenable.merge(const []);

  @override
  State<PrismScaffold> createState() => _PrismScaffoldState();
}

class _PrismScaffoldState extends State<PrismScaffold> {
  final ValueNotifier<bool> _scrolledUnder = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _scrolledUnder.dispose();
    super.dispose();
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical && notification.depth == 0) {
      final under = notification.metrics.pixels > 2.0;
      if (_scrolledUnder.value != under) {
        _scrolledUnder.value = under;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final surface = ScaffoldSurface.of(context);
    final isCompact = surface.isCompact;
    final bottomInset = BottomInsetScope.of(context);
    // A detent sheet fills the height its detent gives it and clips its own
    // corners; any other bottom sheet sizes to its content and brings both.
    final hugsContent = isCompact && !SheetOverhangScope.fillsDetentOf(context);
    // The page's bar floats over its body, which finds the bar's height in
    // its MediaQuery top padding.
    final barFloats = !isCompact;
    final bodyLayer = SafeArea(
      top: !barFloats,
      bottom: false,
      child: ListenableBuilder(
        listenable: widget.headerListenable ?? PrismScaffold._noChange,
        builder: (context, _) {
          final header = widget.headerBuilder?.call(context);
          final hasHeader = header != null;
          final barInset = MediaQuery.paddingOf(context).top;
          final overlap = barFloats
              ? barInset
              : isCompact
              ? sheetAppBarHeight
              : 0.0;
          // A wrapper toggled with the header would remount the body.
          final content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: hugsContent ? MainAxisSize.min : MainAxisSize.max,
            children: [
              if (hasHeader)
                Padding(
                  padding: EdgeInsets.only(top: overlap),
                  child: header,
                ),
              Flexible(
                fit: hugsContent ? FlexFit.loose : FlexFit.tight,
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: hasHeader,
                  child: FloatingBarScope(
                    inset: hasHeader ? 0 : overlap,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _onScrollNotification,
                      child: widget.body,
                    ),
                  ),
                ),
              ),
            ],
          );
          return TopInsetScope(
            inset: hasHeader ? 0 : TopInsetScope.of(context),
            child: FloatingBarScope(
              inset: overlap,
              child: overlap > 0
                  ? _FocusClearOfBar(inset: overlap, child: content)
                  : content,
            ),
          );
        },
      ),
    );
    final foot = widget.foot;
    final fab = widget.floatingActionButton;
    final content = foot != null
        ? BottomInsetScope(
            inset: bottomInset + widget.footInset,
            child: bodyLayer,
          )
        : bodyLayer;
    if (!isCompact) {
      final fabBottom =
          bottomInset +
          (foot != null && !widget.footHidden ? widget.footInset + 16.0 : 16.0);
      return ScrolledUnderScope(
        notifier: _scrolledUnder,
        child: _ScaffoldFrame(
          bar: widget.bar,
          resizeToAvoidBottomInset: widget.resizeToAvoidBottomInset,
          backgroundColor: widget.backgroundColor,
          body: _BodyScope(
            child: foot == null && fab == null
                ? content
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      content,
                      if (fab != null)
                        PositionedDirectional(
                          end: 16,
                          bottom: math.max(
                            16.0,
                            MediaQuery.paddingOf(context).bottom + fabBottom,
                          ),
                          child: fab,
                        ),
                      if (foot != null && !widget.footHidden)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: BarItemPresence.foot(child: foot),
                        ),
                    ],
                  ),
          ),
        ),
      );
    }
    final sheetBody = FloatingHeaderBody(
      backgroundColor:
          widget.backgroundColor ?? SurfaceLevel.page.colorIn(context),
      header: SheetToolBar(
        appBar: widget.bar,
        dragHandle: surface.hasDragHandle,
      ),
      footer: foot == null || widget.footHidden
          ? null
          : BarItemPresence.foot(child: foot),
      body: content,
    );
    final footActions = widget.footActions;
    final footed = footActions != null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                fit: hugsContent ? FlexFit.loose : FlexFit.tight,
                child: sheetBody,
              ),
              footActions,
            ],
          )
        : sheetBody;
    if (!hugsContent) {
      return ScrolledUnderScope(
        notifier: _scrolledUnder,
        child: _ScaffoldFrame(
          resizeToAvoidBottomInset: widget.resizeToAvoidBottomInset,
          backgroundColor: widget.backgroundColor,
          body: footed,
        ),
      );
    }
    final hugging = Column(
      mainAxisSize: MainAxisSize.min,
      children: [Flexible(child: footed)],
    );
    return ScrolledUnderScope(
      notifier: _scrolledUnder,
      child: surface.hasDragHandle
          ? (context.isM3
                ? ClipRRect(
                    borderRadius: bottomSheetRadiusOf(context),
                    child: hugging,
                  )
                : ClipRSuperellipse(
                    borderRadius: bottomSheetRadiusOf(context),
                    child: hugging,
                  ))
          : hugging,
    );
  }
}

/// The bar a [PrismScaffold] lays out: what [builder] draws, floating over a
/// page and clear of the window's controls, above a loading line.
class ScaffoldBar extends StatelessWidget implements PreferredSizeWidget {
  const ScaffoldBar({
    super.key,
    required this.isCompact,
    required this.listenable,
    required this.builder,
    required this.loading,
    this.backgroundColor,
  });

  final bool isCompact;

  final Listenable listenable;
  final WidgetBuilder builder;
  final ValueListenable<bool> loading;
  final Color? backgroundColor;

  @override
  Size get preferredSize =>
      Size.fromHeight(isCompact ? sheetToolbarHeight : pageToolbarHeight);

  Widget _floating(BuildContext context, Widget bar) {
    final top = MediaQuery.paddingOf(context).top;
    return FloatingHeader(
      backgroundColor:
          backgroundColor ?? SurfaceLevel.page.colorOf(context.colorScheme),
      fadeStart: top / (top + pageToolbarHeight),
      overhang: _headerOverhang,
      child: _WindowControlsClearance(child: bar),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.none,
      children: [
        ListenableBuilder(
          listenable: listenable,
          builder: (context, _) {
            final bar = builder(context);
            return isCompact ? bar : _floating(context, bar);
          },
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: -LoadingBar.extent,
          height: LoadingBar.extent,
          child: ValueListenableBuilder(
            valueListenable: loading,
            builder: (_, value, _) => LoadingBar(active: value),
          ),
        ),
      ],
    );
  }
}

class AppBarClearance extends StatelessWidget {
  const AppBarClearance({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: context.appBarInset),
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: FloatingBarScope(inset: 0, child: child),
      ),
    );
  }
}

/// Keeps rebuilds in the body to its own layer (.agents/architecture.md).
class _BodyScope extends StatelessWidget {
  const _BodyScope({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return _BodyBoundary(child: LayoutBuilder(builder: (_, _) => child));
  }
}

class _BodyBoundary extends SingleChildRenderObjectWidget {
  const _BodyBoundary({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBodyBoundary();
}

class _RenderBodyBoundary extends RenderProxyBox {
  @override
  bool get isRepaintBoundary => true;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    child?.layout(constraints);
  }
}

/// Flutter reveals a focused control against the viewport alone, which runs
/// under a floating bar, so keyboard and remote traversal would park it there.
class _FocusClearOfBar extends StatefulWidget {
  const _FocusClearOfBar({required this.inset, required this.child});

  final double inset;
  final Widget child;

  @override
  State<_FocusClearOfBar> createState() => _FocusClearOfBarState();
}

class _FocusClearOfBarState extends State<_FocusClearOfBar> {
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_handleFocusChange);
    super.dispose();
  }

  void _handleFocusChange() {
    final manager = FocusManager.instance;
    final focused = manager.primaryFocus?.context;
    if (manager.highlightMode != FocusHighlightMode.traditional ||
        focused == null ||
        focused.findAncestorStateOfType<_FocusClearOfBarState>() != this) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(focused));
  }

  void _reveal(BuildContext focused) {
    if (!mounted || !focused.mounted) {
      return;
    }
    var scrollable = Scrollable.maybeOf(focused);
    while (scrollable != null && scrollable.position.axis != Axis.vertical) {
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
    final body = context.findRenderObject();
    final target = focused.findRenderObject();
    final viewport = scrollable?.context.findRenderObject();
    if (scrollable == null ||
        body is! RenderBox ||
        target is! RenderBox ||
        viewport is! RenderBox) {
      return;
    }
    final barBottom = body.localToGlobal(Offset.zero).dy + widget.inset;
    final covered = barBottom - target.localToGlobal(Offset.zero).dy;
    if (covered <= 0 || viewport.localToGlobal(Offset.zero).dy >= barBottom) {
      return;
    }
    final position = scrollable.position;
    final delta = axisDirectionIsReversed(position.axisDirection)
        ? covered
        : -covered;
    position.jumpTo(
      (position.pixels + delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// An app bar action from [IconButtonData], standing in a spinner while the
/// action runs.
class AppBarActionButton extends StatelessWidget {
  const AppBarActionButton({super.key, required this.data, this.icon});

  final IconButtonData data;

  /// Stands in for the glyph of [data].
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return IconButton(
      tooltip: data.tooltip,
      isSelected: data.isSelected,
      style: data.isSelected == true
          ? ButtonStyle.from(
              backgroundColor: TonalButtonTheme.glassOf(context)
                  ? null
                  : colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
            )
          : null,
      onPressed: data.isLoading ? null : data.onPressed,
      icon: data.isLoading
          ? ActivityIndicator(size: TonalButtonSize.bar.icon)
          : BarItemGlyph(child: icon ?? GlyphIcon(data.glyph)),
    );
  }
}

const double appBarActionSpace = 4;

const double barButtonGap = 8;
const double _headerOverhang = 16;
const double _iconButtonTapPadding = 4;

/// Where a filled button sits from the app bar edge, leading included: the
/// layout margin iOS gives a compact and a regular width.
double appBarActionInset(bool compact) => compact ? 16 : 20;

double _iconActionInset(bool isMobileView) => isMobileView ? 4 : 8;

double appBarLeadingWidth(bool compact) =>
    TonalButtonSize.bar.button + appBarActionInset(compact) * 2;

/// A phone view or a sheet: an iOS compact width.
bool isCompactBar(BuildContext context, bool isMobileView) {
  final sheet = SheetProvider.of(context)?.type;
  return isMobileView || (sheet != null && sheet != SheetType.page);
}

enum AppBarActionEdge {
  icon,
  container;

  double spaceOf(BuildContext context, bool isMobileView) => switch (this) {
    icon => _iconActionInset(isMobileView) - _tapPaddingOf(context),
    container => appBarActionInset(isCompactBar(context, isMobileView)),
  };

  double get gap => switch (this) {
    icon => appBarActionSpace,
    container => barButtonGap,
  };
}

/// Only the touch platforms ask for the 48 dp target that pads the container out.
double _tapPaddingOf(BuildContext context) =>
    Theme.of(context).tapTargetSize == TapTargetSize.padded
    ? _iconButtonTapPadding
    : 0;

List<Widget> genActions(
  List<Widget> actions, {
  required AppBarActionEdge edge,
}) {
  return <Widget>[
    ...separatedBy(actions, SizedBox(width: edge.gap)),
    ActionEdgeGap(edge),
  ];
}

class ActionEdgeGap extends StatelessWidget {
  const ActionEdgeGap(this.edge, {super.key});

  final AppBarActionEdge edge;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: edge.spaceOf(context, ViewScope.isMobileOf(context)),
    );
  }
}

/// The surface a page or a sheet lays out on, with [bar] over the top of
/// [body], which runs under it with the bar's height as its top padding.
class _ScaffoldFrame extends StatelessWidget {
  const _ScaffoldFrame({
    this.bar,
    required this.resizeToAvoidBottomInset,
    required this.backgroundColor,
    required this.body,
  });

  final PreferredSizeWidget? bar;
  final bool? resizeToAvoidBottomInset;
  final Color? backgroundColor;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final resize = resizeToAvoidBottomInset ?? true;
    final bar = this.bar;
    final barHeight = bar == null
        ? 0.0
        : mediaQuery.padding.top + bar.preferredSize.height;
    var bodyData = mediaQuery.removePadding(removeTop: bar != null);
    if (resize) {
      bodyData = bodyData.removeViewInsets(removeBottom: true);
    }
    if (bar != null) {
      bodyData = bodyData.copyWith(
        padding: bodyData.padding.copyWith(top: barHeight),
      );
    }
    return Surface(
      color: backgroundColor ?? Theme.of(context).scaffoldBackgroundColor,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            right: 0,
            bottom: resize ? mediaQuery.viewInsets.bottom : 0,
            child: Align(
              alignment: Alignment.topLeft,
              child: MediaQuery(data: bodyData, child: body),
            ),
          ),
          if (bar != null)
            Positioned(
              left: 0,
              top: 0,
              right: 0,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: barHeight),
                child: MediaQuery(
                  data: mediaQuery.removePadding(removeBottom: true),
                  child: bar,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A page's or a sheet's bar: the toolbar Material 3's app bar lays out, on
/// no surface of its own. Below the top padding it is [toolbarHeight] tall,
/// a page's bar by default.
class AppBar extends StatelessWidget {
  const AppBar({
    super.key,
    this.leading,
    this.title,
    this.actions = const [],
    this.centerTitle = false,
    this.titleSpacing,
    this.toolbarHeight,
    this.titleTextStyle,
    this.systemOverlayStyle,
    this.clipBehavior = Clip.hardEdge,
  });

  static const _maxTitleTextScale = 1.34;

  final Widget? leading;
  final Widget? title;
  final List<Widget> actions;
  final bool centerTitle;
  final double? titleSpacing;
  final double? toolbarHeight;
  final TextStyle? titleTextStyle;

  /// The status bar over the bar; by default the one that reads on the
  /// page's surface.
  final SystemUiOverlayStyle? systemOverlayStyle;
  final Clip clipBehavior;

  static SystemUiOverlayStyle _overlayStyleOn(Color color) {
    final luminance = color.computeLuminance();
    final style = (luminance + 0.05) * (luminance + 0.05) > 0.15
        ? SystemUiOverlayStyle.dark
        : SystemUiOverlayStyle.light;
    return SystemUiOverlayStyle(
      statusBarColor: const Color(0x00000000),
      statusBarBrightness: style.statusBarBrightness,
      statusBarIconBrightness: style.statusBarIconBrightness,
      systemStatusBarContrastEnforced: style.systemStatusBarContrastEnforced,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final isM3 = context.isM3;
    final effectiveHeight =
        toolbarHeight ?? (isM3 ? m3ToolbarHeight : pageToolbarHeight);
    final compact = isCompactBar(context, ViewScope.isMobileOf(context));
    final leading = this.leading;
    Widget? title = this.title;
    if (title != null) {
      title = MediaQuery.withClampedTextScaling(
        maxScaleFactor: _maxTitleTextScale,
        child: DefaultTextStyle(
          style:
              titleTextStyle ??
              (isM3 ? AppTextStyle.pageTitle : AppTextStyle.title3)
                  .of(context)
                  .copyWith(color: colorScheme.onSurface),
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          child: Semantics(
            namesRoute: switch (defaultTargetPlatform) {
              TargetPlatform.iOS || TargetPlatform.macOS => null,
              _ => true,
            },
            header: true,
            child: _AppBarTitleBox(child: title),
          ),
        ),
      );
    }
    final toolbar = NavigationToolbar(
      leading: leading == null
          ? null
          : ConstrainedBox(
              constraints: BoxConstraints.tightFor(
                width: appBarLeadingWidth(compact),
              ),
              child: leading,
            ),
      middle: title,
      trailing: actions.isEmpty
          ? null
          : IconTheme.merge(
              data: IconThemeData(
                color: colorScheme.onSurfaceVariant,
                size: 24,
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: actions),
            ),
      centerMiddle: centerTitle,
      middleSpacing: titleSpacing ?? NavigationToolbar.kMiddleSpacing,
    );
    return Semantics(
      container: true,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemOverlayStyle ?? _overlayStyleOn(colorScheme.surface),
        // The ink of a control in the bar, which would fall under the
        // header's fade on the page's own surface.
        child: Surface.transparent(
          child: Semantics(
            explicitChildNodes: true,
            child: Align(
              alignment: Alignment.topCenter,
              child: SafeArea(
                bottom: false,
                child: ClipRect(
                  clipBehavior: clipBehavior,
                  child: CustomSingleChildLayout(
                    delegate: _ToolbarLayout(effectiveHeight),
                    child: IconTheme.merge(
                      data: IconThemeData(
                        color: colorScheme.onSurface,
                        size: 24,
                      ),
                      child: DefaultTextStyle(
                        style: AppTextStyle.subheadline
                            .of(context)
                            .copyWith(color: colorScheme.onSurface),
                        child: toolbar,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lays the toolbar out at the foot of a bar that may be cut short.
class _ToolbarLayout extends SingleChildLayoutDelegate {
  const _ToolbarLayout(this.toolbarHeight);

  final double toolbarHeight;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.tighten(height: toolbarHeight);

  @override
  Size getSize(BoxConstraints constraints) =>
      Size(constraints.maxWidth, toolbarHeight);

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      Offset(0, size.height - childSize.height);

  @override
  bool shouldRelayout(_ToolbarLayout oldDelegate) =>
      toolbarHeight != oldDelegate.toolbarHeight;
}

/// Centres the title in its slot without capping its height.
class _AppBarTitleBox extends SingleChildRenderObjectWidget {
  const _AppBarTitleBox({required Widget super.child});

  @override
  _RenderAppBarTitleBox createRenderObject(BuildContext context) =>
      _RenderAppBarTitleBox(textDirection: Directionality.of(context));

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAppBarTitleBox renderObject,
  ) {
    renderObject.textDirection = Directionality.of(context);
  }
}

class _RenderAppBarTitleBox extends RenderAligningShiftedBox {
  _RenderAppBarTitleBox({super.textDirection})
    : super(alignment: Alignment.center);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final inner = constraints.copyWith(maxHeight: double.infinity);
    return constraints.constrain(child!.getDryLayout(inner));
  }

  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final inner = constraints.copyWith(maxHeight: double.infinity);
    final child = this.child;
    if (child == null) {
      return null;
    }
    final result = child.getDryBaseline(inner, baseline);
    if (result == null) {
      return null;
    }
    final childSize = child.getDryLayout(inner);
    return result +
        resolvedAlignment
            .alongOffset(getDryLayout(constraints) - childSize as Offset)
            .dy;
  }

  @override
  void performLayout() {
    child!.layout(
      constraints.copyWith(maxHeight: double.infinity),
      parentUsesSize: true,
    );
    size = constraints.constrain(child!.size);
    alignChild();
  }
}

class _WindowControlsClearance extends StatelessWidget {
  const _WindowControlsClearance({required this.child});

  final Widget child;

  static bool _fillsWindow(BuildContext context) {
    final route = ModalRoute.of(context);
    return route != null &&
        route.opaque &&
        !route.isFirst &&
        route.navigator == Navigator.maybeOf(context, rootNavigator: true);
  }

  @override
  Widget build(BuildContext context) {
    final controls = ViewScope.windowControlsOf(context);
    if (controls.isEmpty || !_fillsWindow(context)) {
      return child;
    }
    final mediaQuery = MediaQuery.of(context);
    final padding = mediaQuery.padding;
    return MediaQuery(
      data: mediaQuery.copyWith(
        padding: padding.copyWith(left: math.max(padding.left, controls.width)),
      ),
      child: child,
    );
  }
}

Iterable<Widget> separatedBy(Iterable<Widget> items, Widget separator) sync* {
  final iterator = items.iterator;
  if (!iterator.moveNext()) {
    return;
  }
  yield iterator.current;
  while (iterator.moveNext()) {
    yield separator;
    yield iterator.current;
  }
}

/// M3 Collapsing TopAppBar 规格。
enum M3AppBarSize {
  small(m3ToolbarHeight),
  medium(m3MediumToolbarHeight),
  large(m3LargeToolbarHeight);

  const M3AppBarSize(this.expandedHeight);
  final double expandedHeight;
}

/// Material 3 Medium / Large 折叠大标题 Sliver 顶栏（供设置首页、「我的」、关于页、
/// 贴吧吧主页等使用；上滑时由 `surface` 平滑过渡到 `surfaceContainer` 并折叠标题）。
class M3CollapsingAppBarSliver extends StatelessWidget {
  const M3CollapsingAppBarSliver({
    super.key,
    required this.title,
    this.leading,
    this.actions = const [],
    this.size = M3AppBarSize.medium,
    this.backgroundColor,
    this.scrolledUnderColor,
    this.expandedContent,
  });

  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final M3AppBarSize size;
  final Color? backgroundColor;
  final Color? scrolledUnderColor;

  /// 可选：展开区额外信息（如吧主页头像/关注数/签到按钮）。
  final Widget? expandedContent;

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    return SliverPersistentHeader(
      pinned: true,
      delegate: _M3CollapsingAppBarDelegate(
        title: title,
        leading: leading,
        actions: actions,
        size: size,
        topPadding: topPadding,
        backgroundColor: backgroundColor,
        scrolledUnderColor: scrolledUnderColor,
        expandedContent: expandedContent,
      ),
    );
  }
}

class _M3CollapsingAppBarDelegate extends SliverPersistentHeaderDelegate {
  const _M3CollapsingAppBarDelegate({
    required this.title,
    required this.leading,
    required this.actions,
    required this.size,
    required this.topPadding,
    required this.backgroundColor,
    required this.scrolledUnderColor,
    required this.expandedContent,
  });

  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final M3AppBarSize size;
  final double topPadding;
  final Color? backgroundColor;
  final Color? scrolledUnderColor;
  final Widget? expandedContent;

  @override
  double get minExtent => topPadding + m3ToolbarHeight;

  @override
  double get maxExtent => topPadding + size.expandedHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final scheme = context.colorScheme;
    final range = math.max(1.0, maxExtent - minExtent);
    final t = (shrinkOffset / range).clamp(0.0, 1.0);
    final bg = Color.lerp(
      backgroundColor ?? scheme.surface,
      scrolledUnderColor ?? scheme.surfaceContainer,
      overlapsContent ? math.max(t, 1.0) : t,
    )!;
    final collapsedOpacity = ((t - 0.55) / 0.45).clamp(0.0, 1.0);
    final expandedOpacity = (1.0 - t * 1.45).clamp(0.0, 1.0);
    final expandedStyle =
        (size == M3AppBarSize.large
                ? AppTextStyle.title1
                : AppTextStyle.title2)
            .of(context, emphasized: true)
            .copyWith(color: scheme.onSurface);
    final collapsedStyle = AppTextStyle.pageTitle
        .of(context)
        .copyWith(color: scheme.onSurface);

    return ColoredBox(
      color: bg,
      child: Padding(
        padding: EdgeInsets.only(top: topPadding),
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            // 展开态大标题与附加内容
            if (expandedOpacity > 0.01)
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: Opacity(
                  opacity: expandedOpacity,
                  child: expandedContent ??
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: expandedStyle,
                      ),
                ),
              ),
            // 紧凑 64dp 顶栏行
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: m3ToolbarHeight,
              child: Row(
                children: [
                  if (leading != null)
                    leading!
                  else
                    const SizedBox(width: 16),
                  Expanded(
                    child: Opacity(
                      opacity: size == M3AppBarSize.small
                          ? 1.0
                          : collapsedOpacity,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: collapsedStyle,
                      ),
                    ),
                  ),
                  ...actions,
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _M3CollapsingAppBarDelegate oldDelegate) =>
      oldDelegate.title != title ||
      oldDelegate.size != size ||
      oldDelegate.topPadding != topPadding ||
      oldDelegate.backgroundColor != backgroundColor ||
      oldDelegate.scrolledUnderColor != scrolledUnderColor ||
      oldDelegate.expandedContent != expandedContent ||
      oldDelegate.leading != leading ||
      oldDelegate.actions != actions;
}
