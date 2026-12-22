import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/haptics.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/loading.dart';
import 'package:prism_ui/shape.dart';
import 'package:prism_ui/surface.dart';
import 'package:prism_ui/ui_style.dart';

/// MD Glass 2.0 统一下拉刷新容器。
///
/// Prism 下显示顶部药丸旋转刷新图标；Material 3 Expressive 下显示 40dp 圆形
/// 悬浮容器（`surfaceContainerLow` + Level-2 阴影 + `primary` 进度弧 / 刷新时
/// 多边形形变加载器），松手弹性回弹。
class PullToRefresh extends StatefulWidget {
  const PullToRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.topInset = 0,
    this.pullGlyph,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final double topInset;
  final Glyph? pullGlyph;

  @override
  State<PullToRefresh> createState() => _PullToRefreshState();
}

class _PullToRefreshState extends State<PullToRefresh>
    with SingleTickerProviderStateMixin {
  static const _threshold = 72.0;
  static const _maxPull = 132.0;
  static const _hold = 54.0;

  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _settle,
    curve: Curves.easeOutCubic,
  );
  final ValueNotifier<double> _pullNotifier = ValueNotifier<double>(0);
  final ValueNotifier<bool> _refreshingNotifier = ValueNotifier<bool>(false);

  double _from = 0;
  double _to = 0;
  bool _atTop = true;
  bool _tracking = false;
  bool _crossedThreshold = false;
  int? _pointer;
  double _startX = 0;
  double _startY = 0;
  double _startPull = 0;

  double get _pull => _pullNotifier.value;
  bool get _refreshing => _refreshingNotifier.value;

  @override
  void initState() {
    super.initState();
    _settle.addListener(_tick);
  }

  @override
  void dispose() {
    _settle.removeListener(_tick);
    _curve.dispose();
    _settle.dispose();
    _pullNotifier.dispose();
    _refreshingNotifier.dispose();
    super.dispose();
  }

  void _tick() {
    final value = _from + (_to - _from) * _curve.value;
    if (value != _pullNotifier.value) {
      _pullNotifier.value = value;
    }
  }

  void _animateTo(double target) {
    _from = _pull;
    _to = target;
    if (context.disableAnimations) {
      _pullNotifier.value = target;
      return;
    }
    _settle
      ..stop()
      ..value = 0
      ..forward();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical) {
      _atTop = notification.metrics.extentBefore <= 0.5;
      if (!_atTop && _tracking && _pull <= 0.5) {
        _tracking = false;
      }
    }
    return false;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_refreshing || _pointer != null) return;
    _pointer = event.pointer;
    _tracking = _atTop;
    _crossedThreshold = false;
    _startX = event.position.dx;
    _startY = event.position.dy;
    _startPull = _pull;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_tracking || event.pointer != _pointer) return;
    final dx = event.position.dx - _startX;
    final dy = event.position.dy - _startY;

    if (_pull <= 0.5) {
      if (dy < -6 || (dx.abs() > 8 && dx.abs() > dy.abs() * 1.15)) {
        _tracking = false;
        return;
      }
    }
    if (dy <= 0 && _startPull <= 0) {
      if (_pull != 0) _pullNotifier.value = 0;
      return;
    }

    final raw = (_startPull + dy * 0.58).clamp(0.0, 420.0);
    final double next;
    if (raw <= _threshold) {
      next = raw;
    } else {
      final extra = raw - _threshold;
      next = _threshold + (_maxPull - _threshold) * (extra / (extra + 88.0));
    }

    if (!_crossedThreshold && next >= _threshold) {
      _crossedThreshold = true;
      Haptics.selectionClick();
    } else if (_crossedThreshold && next < _threshold - 8) {
      _crossedThreshold = false;
    }

    if (next == _pull) return;
    _settle.stop();
    _pullNotifier.value = next;
  }

  void _onPointerEnd(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final tracking = _tracking;
    _tracking = false;
    _crossedThreshold = false;
    if (!tracking) return;
    if (_pull >= _threshold) {
      _start();
    } else if (_pull > 0) {
      _animateTo(0);
    }
  }

  Future<void> _start() async {
    if (_refreshing) return;
    _refreshingNotifier.value = true;
    _animateTo(_hold);
    try {
      await widget.onRefresh();
    } on Object {
      // 由宿主处理错误提示
    } finally {
      if (mounted) {
        _refreshingNotifier.value = false;
        _animateTo(0);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: Listener(
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerEnd,
              onPointerCancel: _onPointerEnd,
              child: widget.child,
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: IgnorePointer(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                _pullNotifier,
                _refreshingNotifier,
              ]),
              builder: (context, _) {
                final pull = _pullNotifier.value;
                final refreshing = _refreshingNotifier.value;
                if (pull <= 0.5 && !refreshing) {
                  return const SizedBox.shrink();
                }
                final scheme = context.colorScheme;
                final isM3 = context.isM3;
                final progress = (pull / _threshold).clamp(0.0, 1.0);
                final ready = pull >= _threshold;
                final shown = refreshing ? 1.0 : progress;
                final overRatio = ((pull - _threshold) / (_maxPull - _threshold))
                    .clamp(0.0, 1.0);
                final scale = refreshing
                    ? 1.0
                    : (0.72 +
                          0.28 * shown +
                          (ready ? 0.06 * (1 - overRatio * 0.4) : 0.0));
                final diameter = isM3 ? 40.0 : 34.0;
                final bg = isM3
                    ? scheme.surfaceContainerLow
                    : SurfaceLevel.floatingOf(scheme).colorOf(scheme);
                final shadows = [
                  BoxShadow(
                    color: scheme.shadow.withValues(
                      alpha: scheme.brightness == Brightness.dark ? 0.4 : 0.16,
                    ),
                    blurRadius: isM3 ? 10 : 12,
                    offset: Offset(0, isM3 ? 3 : 4),
                  ),
                ];

                return Transform.translate(
                  offset: Offset(0, widget.topInset + 6 + pull * 0.55),
                  child: Center(
                    child: Opacity(
                      opacity: shown,
                      child: Transform.scale(
                        scale: scale,
                        child: Container(
                          width: diameter,
                          height: diameter,
                          alignment: Alignment.center,
                          decoration: ShapeDecoration(
                            color: bg,
                            shadows: shadows,
                            shape: isM3 ? const CircleBorder() : AppShape.full,
                          ),
                          child: refreshing
                              ? (isM3
                                    ? const ExpressiveLoadingIndicator(size: 24)
                                    : const ActivityIndicator(size: 16))
                              : isM3
                              ? CustomPaint(
                                  size: const Size.square(22),
                                  painter: _M3PullArcPainter(
                                    progress: progress,
                                    color: ready
                                        ? scheme.primary
                                        : scheme.primary.withValues(alpha: 0.72),
                                  ),
                                )
                              : Transform.rotate(
                                  angle: progress * math.pi * 1.4,
                                  child: GlyphIcon(
                                    widget.pullGlyph ?? Glyphs.sort,
                                    size: 16,
                                    color: ready
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _M3PullArcPainter extends CustomPainter {
  const _M3PullArcPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide / 2 - 2;
    final center = size.center(Offset.zero);
    final sweep = progress * math.pi * 1.75;
    final start = -math.pi / 2 + progress * math.pi * 0.85;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      start,
      sweep,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_M3PullArcPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
