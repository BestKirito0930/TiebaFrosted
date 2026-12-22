import 'dart:async';

import 'package:flutter/services.dart' show PredictiveBackEvent;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/ui_style.dart';

/// 三端统一的 Android 14+ 预测性返回手势宿主。
///
/// 将系统手势进度直接喂给当前路由（`CardPageRoute` / `SharedAxisPageRoute` /
/// 半屏弹窗等），在 [UiStyle.material3] 下叠加 M3 规范的缩放（1.0 → 0.90）、
/// 28dp 圆角与侧移预览反馈。
class PredictiveBackHost extends StatefulWidget {
  const PredictiveBackHost({
    super.key,
    required this.child,
    this.enabled,
    this.enabledResolver,
    this.onNativeBackProgress,
  });

  final Widget child;

  /// 显式开关；为空时调用 [enabledResolver]，都为空时默认启用。
  final bool? enabled;

  /// 供宿主按设置实时读取（每次手势开始时求值，改完开关即时生效）。
  final bool Function(BuildContext context)? enabledResolver;

  /// 收到系统下发的真实非零返回进度时回调（供 Android 宿主判断 ROM 是否原生支持）。
  final VoidCallback? onNativeBackProgress;

  @override
  State<PredictiveBackHost> createState() => _PredictiveBackHostState();
}

class _PredictiveBackHostState extends State<PredictiveBackHost>
    with WidgetsBindingObserver {
  ModalRoute<dynamic>? _route;
  bool _gestureActive = false;
  bool _pendingButtonStart = false;
  bool _reportedNativeProgress = false;
  double _progress = 0.0;
  int _edge = 0; // 0 = left, 1 = right

  bool get _enabled {
    if (widget.enabled != null) return widget.enabled!;
    if (widget.enabledResolver != null) return widget.enabledResolver!(context);
    return true;
  }

  void _reportNativeProgress() {
    if (_reportedNativeProgress) return;
    _reportedNativeProgress = true;
    widget.onNativeBackProgress?.call();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    _pendingButtonStart = false;
    if (_gestureActive) {
      _gestureActive = false;
      _route?.handleCancelBackGesture();
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    final route = _route;
    if (route == null ||
        !_enabled ||
        !route.isCurrent ||
        !route.popGestureEnabled) {
      return false;
    }
    if (backEvent.isButtonEvent) {
      // 部分国产 ROM（如 ColorOS / HyperOS）在 startBackGesture 首帧可能发出
      // (0,0)/progress=0；直接返回 false 会导致框架丢弃后续所有进度事件。
      // 先占位等待：一旦收到 >0 进度即升级为跟手预览，直接 commit 则走普通 maybePop。
      _pendingButtonStart = true;
      _gestureActive = false;
      _edge = backEvent.swipeEdge.index;
      _progress = 0.0;
      return true;
    }
    _pendingButtonStart = false;
    _gestureActive = true;
    _edge = backEvent.swipeEdge.index;
    _progress = backEvent.progress;
    if (_progress > 0) {
      _reportNativeProgress();
    }
    route.handleStartBackGesture(progress: 1 - backEvent.progress);
    if (mounted) setState(() {});
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (_pendingButtonStart) {
      if (backEvent.progress <= 0) return;
      final route = _route;
      if (route == null ||
          !_enabled ||
          !route.isCurrent ||
          !route.popGestureEnabled) {
        _pendingButtonStart = false;
        return;
      }
      _pendingButtonStart = false;
      _gestureActive = true;
      _edge = backEvent.swipeEdge.index;
      _progress = backEvent.progress;
      _reportNativeProgress();
      route.handleStartBackGesture(progress: 1 - backEvent.progress);
      if (mounted) setState(() {});
      return;
    }
    if (!_gestureActive) return;
    _progress = backEvent.progress;
    if (_progress > 0) {
      _reportNativeProgress();
    }
    _route?.handleUpdateBackGestureProgress(progress: 1 - backEvent.progress);
    if (mounted) setState(() {});
  }

  @override
  void handleCommitBackGesture() {
    if (_pendingButtonStart) {
      _pendingButtonStart = false;
      _progress = 0.0;
      final route = _route;
      if (route != null && route.isCurrent) {
        unawaited(route.navigator?.maybePop());
      }
      return;
    }
    if (!_gestureActive) return;
    _gestureActive = false;
    _progress = 0.0;
    _reportedNativeProgress = false;
    _route?.handleCommitBackGesture();
    if (mounted) setState(() {});
  }

  @override
  void handleCancelBackGesture() {
    if (_pendingButtonStart) {
      _pendingButtonStart = false;
      _progress = 0.0;
      return;
    }
    if (!_gestureActive) return;
    _gestureActive = false;
    _progress = 0.0;
    _reportedNativeProgress = false;
    _route?.handleCancelBackGesture();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!_gestureActive || !context.isM3 || _progress <= 0) {
      return widget.child;
    }
    final p = _progress.clamp(0.0, 1.0);
    final scale = 1.0 - 0.10 * p;
    final dx = (_edge == 0 ? 1.0 : -1.0) * 16.0 * p;
    final radius = BorderRadius.circular(28.0 * p);
    return Transform.translate(
      offset: Offset(dx, 0),
      child: Transform.scale(
        scale: scale,
        child: ClipRRect(borderRadius: radius, child: widget.child),
      ),
    );
  }
}
