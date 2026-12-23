import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' hide PredictiveBackHost;

import '../predictive_back.dart';

/// 半屏弹窗的非线性物理参数与几何计算工具。
///
/// 抽成纯函数便于在单测里直接校验弹簧过冲、中断连续性与阻尼橡皮筋曲线。
abstract final class HalfSheetPhysics {
  /// 进场欠阻尼弹簧：起步响应快、带 ~1.1% 的轻柔物理回弹，落在 440ms 内收稳。
  static final SpringDescription enterSpring =
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 400.0,
        ratio: 0.82,
      );

  /// 档位切换 / 拖拽回弹弹簧：与进场同源，保证整套手势与弹入拥有统一的物理阻尼质感。
  static final SpringDescription detentSpring =
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 420.0,
        ratio: 0.82,
      );

  /// 临界阻尼速度承接弹簧：拖拽快速下甩关闭、取消关闭回弹时使用，无多余往复抖动。
  static final SpringDescription velocitySpring =
      SpringDescription.withDampingRatio(
        mass: 1.0,
        stiffness: 520.0,
        ratio: 1.0,
      );

  /// 进场总时长（与 [enterSpring] 结算窗口匹配）。
  static const Duration enterDuration = Duration(milliseconds: 440);

  /// 程序化退场时长（比进场更利落，不拖泥带水）。
  static const Duration exitDuration = Duration(milliseconds: 260);

  /// 进场弹簧曲线：0 -> ~1.011 -> 1.0，允许轻微过冲（由底部裙边无缝吸收）。
  static final Curve enterCurve = SpringCurve(
    enterSpring,
    seconds: enterDuration.inMicroseconds / Duration.microsecondsPerSecond,
  );

  /// 程序化退场的快速离场曲线（t: 0 -> 1 表示已离场比例，初段极快、末段柔收）。
  static const Curve exitEase = Cubic(0.22, 1.0, 0.36, 1.0);

  /// 缩放进场曲线：比位移略早展开完毕，形成立体浮现感。
  static const Curve scaleCurve = Curves.easeOutQuart;

  /// 背景遮罩曲线：始终压在 [0, 1]，不随面板过冲闪亮。
  static const Curve scrimCurve = Curves.easeOutCubic;

  /// 物理弹簧结算容差。
  static const Tolerance settleTolerance = Tolerance(
    distance: 0.001,
    velocity: 0.02,
  );

  /// 高度吸附容差（逻辑像素）。
  static const Tolerance heightTolerance = Tolerance(
    distance: 0.5,
    velocity: 12.0,
  );

  /// iOS 风格对数橡皮筋：超过最高档位继续上拉时呈非线性递增阻力。
  static double rubberBand(
    double overshoot, {
    double extent = 72.0,
    double coefficient = 0.55,
  }) {
    if (overshoot <= 0 || extent <= 0) return 0;
    return (1 - 1 / (overshoot * coefficient / extent + 1)) * extent;
  }

  /// 计算进场 / 退场 / 中断衔接的连续视觉进度。
  ///
  /// - 进场（`status == forward`）：走 [enterCurve]，可略大于 1.0 呈现物理过冲；
  /// - 程序化退场（`status == reverse` 且非物理甩出）：从 [reverseStartVisual] 平滑
  ///   经 [exitEase] 落回 0，即便在进场中途被立刻打断也没有一像素跳变；
  /// - 拖拽跟手或物理速度承接时：`direct == true`，直接透传原始进度。
  static double resolveVisualProgress({
    required double raw,
    required AnimationStatus status,
    required bool direct,
    required bool disableAnimations,
    double reverseStartRaw = 1.0,
    double reverseStartVisual = 1.0,
  }) {
    if (disableAnimations) {
      return raw > 0 ? 1.0 : 0.0;
    }
    if (direct) {
      return raw.clamp(0.0, 1.0);
    }
    return switch (status) {
      AnimationStatus.completed => 1.0,
      AnimationStatus.dismissed => 0.0,
      AnimationStatus.forward => enterCurve.transform(raw.clamp(0.0, 1.0)),
      AnimationStatus.reverse => () {
        if (reverseStartRaw <= precisionErrorTolerance) return 0.0;
        final u = ((reverseStartRaw - raw) / reverseStartRaw).clamp(0.0, 1.0);
        return reverseStartVisual * (1.0 - exitEase.transform(u));
      }(),
    };
  }

  /// 计算当前视口下的半屏 / 展开高度与最大宽度。
  static ({
    double halfHeight,
    double expandedHeight,
    double maxHeight,
    double maxWidth,
  })
  layoutMetrics({
    required Size viewport,
    required double topInset,
    required double bottomInset,
    required double keyboard,
    double initialHeightFactor = 0.54,
    double expandedHeightFactor = 0.86,
    double maxSheetWidth = 640.0,
  }) {
    final maxAllowed = math.max(
      180.0,
      viewport.height - topInset - 18.0 - keyboard,
    );
    final rawExpanded = (viewport.height * expandedHeightFactor)
        .clamp(math.min(240.0, maxAllowed), maxAllowed)
        .toDouble();
    final double rawHalf;
    if (keyboard > 60) {
      // 软键盘升起时，半屏档位保持紧凑舒适的输入区高度，让上方帖子上下文继续可见；
      // 若用户仍想看更多内容，可上拉手柄展开到 maxAllowed。
      final idealAboveKeyboard = math.min(
        viewport.height * initialHeightFactor,
        math.max(248.0, (viewport.height - keyboard - topInset) * 0.62),
      );
      rawHalf = idealAboveKeyboard.clamp(
        math.min(220.0, maxAllowed),
        math.min(360.0, maxAllowed),
      );
    } else {
      final minHalf = math.min(320.0, maxAllowed);
      rawHalf = (viewport.height * initialHeightFactor + bottomInset * 0.25)
          .clamp(minHalf, maxAllowed);
    }
    final expanded = math.max(rawHalf, rawExpanded);
    final width = viewport.width >= maxSheetWidth
        ? maxSheetWidth
        : viewport.width;
    return (
      halfHeight: rawHalf,
      expandedHeight: expanded,
      maxHeight: maxAllowed,
      maxWidth: width,
    );
  }
}

/// 暴露给半屏内容区使用的控制器：可查询/切换展开状态、响应手柄拖拽并触发平滑关闭。
class HalfSheetController {
  HalfSheetController._({
    required this.routeAnimation,
    required this.expandedListenable,
    required this.draggingListenable,
    required this.toggleExpand,
    required this.setExpanded,
    required this.dismiss,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
  });

  /// 路由原始动画（用于精准判断弹入进度、在合适帧请求输入框焦点）。
  final Animation<double> routeAnimation;

  /// 当前是否处于「展开（高档位）」状态。
  final ValueListenable<bool> expandedListenable;

  /// 用户是否正在垂直拖动面板（用于手柄胶囊微形变反馈）。
  final ValueListenable<bool> draggingListenable;

  bool get isExpanded => expandedListenable.value;

  final VoidCallback toggleExpand;
  final ValueChanged<bool> setExpanded;
  final void Function([Object? result]) dismiss;
  final VoidCallback onDragStart;
  final ValueChanged<double> onDragUpdate;
  final ValueChanged<double> onDragEnd;
  final VoidCallback onDragCancel;
}

/// 让半屏内的任意子组件都能读取 [HalfSheetController]。
class HalfSheetScope extends InheritedWidget {
  const HalfSheetScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final HalfSheetController controller;

  static HalfSheetController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HalfSheetScope>()?.controller;

  static HalfSheetController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(controller != null, 'No HalfSheetScope found above $context.');
    return controller!;
  }

  @override
  bool updateShouldNotify(HalfSheetScope oldWidget) =>
      !identical(controller, oldWidget.controller);
}

/// 在根导航器上弹出一个物理驱动的非线性半屏面板。
Future<T?> showFrostedHalfSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double initialHeightFactor = 0.54,
  double expandedHeightFactor = 0.86,
  double maxWidth = 640.0,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
}) {
  final disableAnimations =
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  return navigator.push<T>(
    FrostedHalfSheetRoute<T>(
      builder: builder,
      barrierColor: context.isM3
          ? context.colorScheme.m3Scrim
          : context.colorScheme.modalScrim,
      barrierLabel: UiLocalizations.of(context).close,
      barrierDismissible: barrierDismissible,
      initialHeightFactor: initialHeightFactor,
      expandedHeightFactor: expandedHeightFactor,
      maxWidth: maxWidth,
      disableAnimations: disableAnimations,
    ),
  );
}

/// 物理驱动的非线性半屏弹窗路由。
///
/// 特点：
/// - 进场走欠阻尼弹簧曲线（带 ~1.1% 轻柔过冲 + 底部防露底裙边 + 立体微缩放 + 超椭圆圆角展开）；
/// - 程序化退场走快速非线性能量衰减，进场中途被打断也能无缝衔接；
/// - 交互拖拽与预测性返回均 1:1 跟手，松手时通过 [createSimulation] 把真实手指速度
///   原样移交给弹簧物理模拟，消除一切顿挫或回闪。
class FrostedHalfSheetRoute<T> extends PopupRoute<T>
    with SheetCoverRouteMixin<T>, PredictiveBackMotion<T> {
  FrostedHalfSheetRoute({
    required this.builder,
    required Color barrierColor,
    required this.barrierLabel,
    this.barrierDismissible = true,
    this.initialHeightFactor = 0.54,
    this.expandedHeightFactor = 0.86,
    this.maxWidth = 640.0,
    this.disableAnimations = false,
  }) : _barrierColor = barrierColor;

  final WidgetBuilder builder;
  final Color _barrierColor;
  final double initialHeightFactor;
  final double expandedHeightFactor;
  final double maxWidth;
  final bool disableAnimations;

  @override
  final bool barrierDismissible;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => _barrierColor;

  @override
  Duration get transitionDuration =>
      disableAnimations ? Duration.zero : HalfSheetPhysics.enterDuration;

  @override
  Duration get reverseTransitionDuration =>
      disableAnimations ? Duration.zero : HalfSheetPhysics.exitDuration;

  /// 用户正在主动拖拽或使用预测性返回：期间绕过非线性曲线，保证 1:1 跟手。
  bool _interactiveDrag = false;

  /// 本次退场或回弹由真实物理 [SpringSimulation] 驱动，直接读 `controller.value`。
  bool _physicsMotion = false;

  /// 下甩关闭时暂存的归一化速度（负值，单位：进度/秒），在 [createSimulation] 中消费。
  double? _pendingDismissVelocity;

  /// 退场开始瞬间的原始/视觉进度快照，保证进场中途打断也能连续过渡。
  double _reverseStartRaw = 1.0;
  double _reverseStartVisual = 1.0;
  AnimationStatus _lastStatus = AnimationStatus.dismissed;

  bool get _useDirectProgress => _interactiveDrag || _physicsMotion;

  double visualProgress() {
    final anim = animation;
    if (anim == null) return 0.0;
    return HalfSheetPhysics.resolveVisualProgress(
      raw: anim.value,
      status: anim.status,
      direct: _useDirectProgress,
      disableAnimations: disableAnimations,
      reverseStartRaw: _reverseStartRaw,
      reverseStartVisual: _reverseStartVisual,
    );
  }

  void _handleStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.reverse && !_physicsMotion) {
      final raw = animation?.value ?? 1.0;
      _reverseStartRaw = raw;
      _reverseStartVisual = _lastStatus == AnimationStatus.forward
          ? HalfSheetPhysics.enterCurve.transform(raw.clamp(0.0, 1.0))
          : raw.clamp(0.0, 1.0);
    } else if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _interactiveDrag = false;
      _physicsMotion = false;
      _pendingDismissVelocity = null;
      _reverseStartRaw = 1.0;
      _reverseStartVisual = status == AnimationStatus.completed ? 1.0 : 0.0;
    }
    _lastStatus = status;
  }

  @override
  void install() {
    super.install();
    animation!.addStatusListener(_handleStatusChanged);
  }

  @override
  void dispose() {
    animation?.removeStatusListener(_handleStatusChanged);
    super.dispose();
  }

  void _setDragProgress(double value) {
    final ctrl = controller;
    if (ctrl == null) return;
    _interactiveDrag = true;
    _physicsMotion = false;
    // 拖拽过程中不触碰 0.0，避免松手前误触发 dismissed 状态导致退场收尾异常。
    ctrl.value = value.clamp(0.002, 1.0);
  }

  void _restoreFromDrag(double normalizedVelocity) {
    final ctrl = controller;
    if (ctrl == null) return;
    _interactiveDrag = false;
    if (disableAnimations || ctrl.value >= 1.0 - precisionErrorTolerance) {
      _physicsMotion = false;
      ctrl.value = 1.0;
      return;
    }
    _physicsMotion = true;
    final v = math.max(normalizedVelocity, 0.0);
    final sim = ArrivingSimulation(
      SpringSimulation(
        HalfSheetPhysics.velocitySpring,
        ctrl.value,
        1.0,
        v,
        tolerance: HalfSheetPhysics.settleTolerance,
        snapToEnd: true,
      ),
      end: 1.0,
    );
    ctrl.animateWith(sim);
  }

  void _dismissFromDrag(double normalizedDownVelocity) {
    final ctrl = controller;
    if (ctrl == null || !isCurrent) return;
    _interactiveDrag = false;
    if (disableAnimations) {
      navigator?.pop();
      return;
    }
    _physicsMotion = true;
    _pendingDismissVelocity = -math.max(normalizedDownVelocity.abs(), 1.4);
    navigator?.pop();
  }

  @override
  Simulation? createSimulation({required bool forward}) {
    if (disableAnimations) return null;
    if (!forward && _pendingDismissVelocity != null) {
      final velocity = _pendingDismissVelocity!;
      _pendingDismissVelocity = null;
      final from = controller!.value;
      if (from <= precisionErrorTolerance) {
        return null;
      }
      return ArrivingSimulation(
        SpringSimulation(
          HalfSheetPhysics.velocitySpring,
          from,
          0.0,
          velocity,
          tolerance: HalfSheetPhysics.settleTolerance,
          snapToEnd: true,
        ),
        end: 0.0,
      );
    }
    return null;
  }

  // 系统预测手势和页内拖拽走同一套物理：手势期间绕开非线性曲线 1:1 跟手，
  // 松手把真实速度交给弹簧，取消回弹、提交按速度收尾。
  @override
  bool get predictiveReduceMotion => disableAnimations;

  @override
  void predictiveStart(PredictiveBackSample sample) {
    _interactiveDrag = true;
    _physicsMotion = false;
    super.predictiveStart(sample);
  }

  @override
  void predictiveUpdate(PredictiveBackSample sample) {
    _interactiveDrag = true;
    super.predictiveUpdate(sample);
  }

  @override
  void predictiveCommit(PredictiveBackSample sample) {
    _interactiveDrag = false;
    if (isCurrent) {
      if (!disableAnimations) {
        _physicsMotion = true;
        // 速度按进度/秒换算回与下甩相同的量纲：面板越高，同一进度速度对应
        // 的手指速度越快。
        _pendingDismissVelocity = -math.max(
          sample.velocity.abs() * 0.9 + 1.4,
          1.4,
        );
      }
      navigator?.pop();
    }
    navigator?.didStopUserGesture();
  }

  @override
  void predictiveCancel(PredictiveBackSample sample) {
    _interactiveDrag = false;
    _restoreFromDrag(sample.velocity.abs() * 0.9 + 1.8);
    navigator?.didStopUserGesture();
  }

  @override
  Widget buildModalBarrier() {
    final color = barrierColor;
    if (color == null || color.a == 0 || offstage) {
      return ModalBarrier(
        dismissible: barrierDismissible,
        semanticsLabel: barrierLabel,
        barrierSemanticsDismissible: semanticsDismissible,
      );
    }
    final anim = animation!;
    return AnimatedBuilder(
      animation: anim,
      builder: (context, _) {
        final progress = visualProgress().clamp(0.0, 1.0);
        final t = _useDirectProgress
            ? progress
            : HalfSheetPhysics.scrimCurve.transform(progress);
        return ModalBarrier(
          color: color.withValues(alpha: color.a * t),
          dismissible: barrierDismissible,
          semanticsLabel: barrierLabel,
          barrierSemanticsDismissible: semanticsDismissible,
        );
      },
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return ElevatedSurfaceTheme(
      child: PredictiveBackHost(child: _FrostedHalfSheetHost<T>(route: this)),
    );
  }
}

class _FrostedHalfSheetHost<T> extends StatefulWidget {
  const _FrostedHalfSheetHost({required this.route});

  final FrostedHalfSheetRoute<T> route;

  @override
  State<_FrostedHalfSheetHost<T>> createState() =>
      _FrostedHalfSheetHostState<T>();
}

class _FrostedHalfSheetHostState<T> extends State<_FrostedHalfSheetHost<T>>
    with SingleTickerProviderStateMixin {
  /// 底部过冲裙边高度：进场欠阻尼微回弹或橡皮筋上拉时不会在屏幕底缘露缝。
  static const double _overshootSkirt = 64.0;

  /// 下拉超过该比例或下甩速度超过阈值时触发关闭。
  static const double _dismissRatio = 0.28;
  static const double _dismissFlingVelocity = 650.0;
  static const double _expandFlingVelocity = 420.0;

  /// 驱动「半屏 ↔ 展开」与橡皮筋回弹的无界物理控制器。
  /// 值为 `0.0` 表示半屏档位，`1.0` 表示展开档位，允许轻微越界实现弹簧过冲。
  late final AnimationController _expandController =
      AnimationController.unbounded(vsync: this, value: 0.0);

  final ValueNotifier<bool> _expanded = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _dragging = ValueNotifier<bool>(false);
  final ValueNotifier<double> _overpull = ValueNotifier<double>(0.0);

  late final HalfSheetController _sheetController = HalfSheetController._(
    routeAnimation: widget.route.animation!,
    expandedListenable: _expanded,
    draggingListenable: _dragging,
    toggleExpand: _toggleExpand,
    setExpanded: _animateExpandTo,
    dismiss: _dismiss,
    onDragStart: _handleDragStart,
    onDragUpdate: _handleDragUpdate,
    onDragEnd: _handleDragEnd,
    onDragCancel: _handleDragCancel,
  );

  double _halfHeight = 420.0;
  double _expandedHeight = 680.0;

  double get _expandSpan => math.max(_expandedHeight - _halfHeight, 1.0);

  @override
  void dispose() {
    _expandController.dispose();
    _expanded.dispose();
    _dragging.dispose();
    _overpull.dispose();
    super.dispose();
  }

  void _dismiss([Object? result]) {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(result);
  }

  void _toggleExpand() => _animateExpandTo(!_expanded.value);

  void _animateExpandTo(bool expand, {double velocity = 0.0}) {
    _expanded.value = expand;
    _overpull.value = 0.0;
    final target = expand ? 1.0 : 0.0;
    if (widget.route.disableAnimations) {
      _expandController.value = target;
      return;
    }
    final sim = SpringSimulation(
      HalfSheetPhysics.detentSpring,
      _expandController.value,
      target,
      velocity,
      tolerance: HalfSheetPhysics.settleTolerance,
    );
    _expandController.animateWith(sim);
  }

  void _handleDragStart() {
    _expandController.stop();
    _overpull.value = 0.0;
    _dragging.value = true;
  }

  void _handleDragUpdate(double dy) {
    final route = widget.route;
    if (route.animation!.status == AnimationStatus.reverse) return;
    final upDelta = -dy;
    final routeProgress = route.animation!.value;

    if (upDelta < 0) {
      // 向下拖：先释放顶部过拉 -> 缩回半屏档位 -> 继续下拖则直接拉低路由进场进度。
      var down = -upDelta;
      if (_overpull.value > 0) {
        final release = math.min(down, _overpull.value);
        _overpull.value -= release;
        down -= release;
      }
      if (down > 0 && _expandController.value > 0 && routeProgress >= 1.0) {
        final span = _expandSpan;
        final currentPx = _expandController.value * span;
        final shrink = math.min(down, currentPx);
        _expandController.value = (currentPx - shrink) / span;
        down -= shrink;
      }
      if (down > 0) {
        if (_expanded.value) _expanded.value = false;
        final denom = math.max(_halfHeight, 200.0);
        route._setDragProgress(routeProgress - down / denom);
      }
    } else if (upDelta > 0) {
      // 向上拖：先恢复下拉位移 -> 向展开档位生长 -> 超出最高档位进入橡皮筋阻尼。
      var up = upDelta;
      if (routeProgress < 1.0) {
        final denom = math.max(_halfHeight, 200.0);
        final restore = math.min(up, (1.0 - routeProgress) * denom);
        route._setDragProgress(routeProgress + restore / denom);
        up -= restore;
      }
      if (up > 0 && _expandedHeight > _halfHeight + 4.0) {
        final span = _expandSpan;
        final remaining = math.max(0.0, (1.0 - _expandController.value) * span);
        final grow = math.min(up, remaining);
        _expandController.value =
            (_expandController.value * span + grow) / span;
        up -= grow;
      }
      if (up > 0) {
        _overpull.value += up;
      }
    }
  }

  void _handleDragEnd(double velocityDy) {
    _dragging.value = false;
    final route = widget.route;
    final routeProgress = route.animation!.value;
    final hasTwoDetents = _expandedHeight > _halfHeight + 24.0;

    // 情况 1：已经拉进关闭区（routeProgress < 1.0）。
    if (routeProgress < 1.0) {
      final denom = math.max(_halfHeight, 200.0);
      final draggedFraction = 1.0 - routeProgress;
      final shouldDismiss =
          velocityDy > _dismissFlingVelocity ||
          (draggedFraction > _dismissRatio && velocityDy > -250.0);
      if (shouldDismiss) {
        FocusManager.instance.primaryFocus?.unfocus();
        route._dismissFromDrag(velocityDy / denom);
      } else {
        route._restoreFromDrag(-velocityDy / denom);
        _expanded.value = false;
        _expandController.value = 0.0;
      }
      return;
    }

    // 情况 2：在半屏 / 展开档位区间释放。
    final currentExpand = _expandController.value;
    if (velocityDy > _dismissFlingVelocity && currentExpand < 0.35) {
      // 在半屏附近猛力下滑：直接丝滑关闭，不必先停顿。
      FocusManager.instance.primaryFocus?.unfocus();
      route._dismissFromDrag(velocityDy / math.max(_halfHeight, 200.0));
      return;
    }

    if (!hasTwoDetents) {
      _animateExpandTo(false);
      return;
    }

    final span = _expandSpan;
    // 从橡皮筋过拉位置松手：把视觉上的橡皮筋高度映射回展开控制器再弹簧回位。
    if (_overpull.value > 0) {
      final visualExtra = HalfSheetPhysics.rubberBand(_overpull.value);
      _overpull.value = 0.0;
      _expandController.value = 1.0 + visualExtra / span;
    }

    final upVelocity = -velocityDy;
    final targetExpand = upVelocity > _expandFlingVelocity
        ? true
        : upVelocity < -_expandFlingVelocity
        ? false
        : currentExpand >= 0.45;
    final normalizedVelocity = (upVelocity / span).clamp(-8.0, 8.0);
    _animateExpandTo(targetExpand, velocity: normalizedVelocity);
  }

  void _handleDragCancel() {
    _dragging.value = false;
    _overpull.value = 0.0;
    final route = widget.route;
    if (route.animation!.value < 1.0) {
      route._restoreFromDrag(0.0);
    } else {
      _animateExpandTo(_expanded.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final route = widget.route;
    final scheme = context.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final metrics = HalfSheetPhysics.layoutMetrics(
      viewport: mq.size,
      topInset: mq.padding.top,
      bottomInset: mq.padding.bottom,
      keyboard: mq.viewInsets.bottom,
      initialHeightFactor: route.initialHeightFactor,
      expandedHeightFactor: route.expandedHeightFactor,
      maxSheetWidth: route.maxWidth,
    );
    _halfHeight = metrics.halfHeight;
    _expandedHeight = metrics.expandedHeight;

    final isM3 = context.isM3;
    final sheetSurfaceColor = isM3
        ? scheme.surfaceContainerLow
        : (isDark
              ? SurfaceLevel.page.colorOf(scheme)
              : SurfaceLevel.card.colorOf(scheme));
    final borderColor = isM3
        ? Colors.transparent
        : scheme.outlineVariant.withValues(alpha: isDark ? 0.36 : 0.28);
    final shadowColor = Color.fromARGB(isDark ? 92 : 34, 0, 0, 0);

    // 子树由 RepaintBoundary 隔离：动画逐帧变换时仅合成本层，不重绘内部输入框与表情网格。
    final sheetChild = RepaintBoundary(
      child: MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: HalfSheetScope(
          controller: _sheetController,
          child: SurfaceScope(
            level: SurfaceLevel.page,
            child: Builder(builder: route.builder),
          ),
        ),
      ),
    );

    final mergedMotion = Listenable.merge([
      route.animation!,
      _expandController,
      _overpull,
    ]);

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
        // ClipRect 覆盖键盘以上的整块视口：顶部的柔和阴影与弹簧过冲完全不被裁切，
        // 底部的过冲裙边则精准裁切在视口底缘 / 键盘顶缘。
        child: ClipRect(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: AnimatedBuilder(
              animation: mergedMotion,
              child: sheetChild,
              builder: (context, child) {
                final visualP = route.visualProgress();
                final clampedP = visualP.clamp(0.0, 1.0);
                final expandT = _expandController.value;
                final expandClamped = expandT.clamp(0.0, 1.0);

                // 当前逻辑高度：半屏 ↔ 展开，叠加橡皮筋阻尼（允许弹簧微过冲）。
                final extraRubber = HalfSheetPhysics.rubberBand(
                  _overpull.value,
                );
                final targetHeight =
                    _halfHeight +
                    expandT * (_expandedHeight - _halfHeight) +
                    extraRubber;
                final sheetHeight = targetHeight
                    .clamp(
                      math.min(180.0, metrics.maxHeight),
                      metrics.maxHeight + 56.0,
                    )
                    .toDouble();

                // 1. 垂直位移动画：visualP > 1 时向上微过冲 ~5px，由底部裙边无缝吸收。
                final dy = (1.0 - visualP) * sheetHeight;

                // 2. 立体微缩放（底边居中锚点）：从 0.955 非线性浮现至 1.0。
                final scaleT = route._useDirectProgress
                    ? clampedP
                    : HalfSheetPhysics.scaleCurve.transform(clampedP);
                final scale = lerpDouble(0.955, 1.0, scaleT)!;

                // 3. 顶部超椭圆圆角形态过渡：进场 18 -> 28，展开至高档位 28 -> 24。
                final restCorner = lerpDouble(
                  context.corner(AppCorner.xxl),
                  context.corner(AppCorner.xl),
                  expandClamped,
                )!;
                final topCorner = lerpDouble(
                  context.corner(18),
                  restCorner,
                  clampedP,
                )!;

                // 4. 内容透明度快入（前 45% 即完全不透明）。
                // 必须始终保留同一棵 Opacity 节点，切忌条件拆包/包裹导致拖拽越过阈值时子树被重建！
                // （RenderOpacity 在 opacity == 1.0 时自带零图层直绘优化，无额外合成开销。）
                final contentOpacity = route.disableAnimations
                    ? (clampedP > 0 ? 1.0 : 0.0)
                    : (clampedP / 0.45).clamp(0.0, 1.0);

                final shape = isM3
                    ? RoundedRectangleBorder(
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(
                            lerpDouble(
                              context.corner(20),
                              context.corner(M3Corner.xl),
                              clampedP,
                            )!,
                          ),
                        ),
                      )
                    : RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(topCorner),
                        ),
                        side: BorderSide(color: borderColor, width: 0.6),
                      );

                return ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: metrics.maxWidth),
                  child: SizedBox(
                    width: double.infinity,
                    height: sheetHeight,
                    child: Transform(
                      alignment: Alignment.bottomCenter,
                      transform: Matrix4.identity()
                        ..translateByDouble(0.0, dy, 0.0, 1.0)
                        ..scaleByDouble(scale, scale, 1.0, 1.0),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // 底部过冲裙边：当面板因欠阻尼弹簧向上微过冲时填满底缘，永不露底缝。
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: -_overshootSkirt,
                            height: _overshootSkirt + 4,
                            child: ColoredBox(color: sheetSurfaceColor),
                          ),
                          Positioned.fill(
                            child: DecoratedBox(
                              key: const ValueKey('frosted-half-sheet-card'),
                              decoration: ShapeDecoration(
                                color: sheetSurfaceColor,
                                shape: shape,
                                shadows: [
                                  BoxShadow(
                                    color: shadowColor,
                                    blurRadius: 28,
                                    offset: const Offset(0, -4),
                                  ),
                                ],
                              ),
                              child: ClipPath(
                                clipper: ShapeBorderClipper(shape: shape),
                                // Opaque Listener 挡住面板内部空白处的点击，防止穿透到背后的 ModalBarrier 误关闭。
                                child: Listener(
                                  behavior: HitTestBehavior.opaque,
                                  child: Opacity(
                                    opacity: contentOpacity,
                                    child: child,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// 半屏顶部手柄条：自带可拖动区域，拖动时横向柔和延展并提亮。
class FrostedHalfSheetHandle extends StatelessWidget {
  const FrostedHalfSheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    final sheet = HalfSheetScope.maybeOf(context);
    final scheme = context.colorScheme;
    final disableAnimations = context.disableAnimations;

    Widget buildPill(bool dragging) {
      final isM3 = context.isM3;
      return Center(
        child: Padding(
          padding: EdgeInsets.only(top: isM3 ? 12 : 10, bottom: isM3 ? 8 : 6),
          child: AnimatedContainer(
            duration: disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: dragging ? 46 : (isM3 ? 32 : 36),
            height: 4,
            decoration: ShapeDecoration(
              color: scheme.onSurfaceVariant.withValues(
                alpha: dragging ? 0.58 : (isM3 ? 0.40 : 0.32),
              ),
              shape: isM3
                  ? RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(M3Corner.full),
                    )
                  : AppShape.full,
            ),
          ),
        ),
      );
    }

    if (sheet == null) return buildPill(false);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) => sheet.onDragStart(),
      onVerticalDragUpdate: (d) => sheet.onDragUpdate(d.delta.dy),
      onVerticalDragEnd: (d) => sheet.onDragEnd(d.primaryVelocity ?? 0.0),
      onVerticalDragCancel: sheet.onDragCancel,
      onDoubleTap: sheet.toggleExpand,
      child: ValueListenableBuilder<bool>(
        valueListenable: sheet.draggingListenable,
        builder: (_, dragging, _) => buildPill(dragging),
      ),
    );
  }
}

/// 可参与半屏垂直拖动的头部容器：在标题栏区域上下拖动也能无缝拉起/收起面板。
class FrostedHalfSheetDragArea extends StatelessWidget {
  const FrostedHalfSheetDragArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sheet = HalfSheetScope.maybeOf(context);
    if (sheet == null) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: (_) => sheet.onDragStart(),
      onVerticalDragUpdate: (d) => sheet.onDragUpdate(d.delta.dy),
      onVerticalDragEnd: (d) => sheet.onDragEnd(d.primaryVelocity ?? 0.0),
      onVerticalDragCancel: sheet.onDragCancel,
      child: child,
    );
  }
}
