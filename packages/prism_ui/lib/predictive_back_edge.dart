import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show SwipeEdge;
import 'package:flutter/widgets.dart';

import 'predictive_back.dart';

/// Where the host has excused an edge from the system, this drives the same
/// predictive back preview from the raw touches that arrive instead.
///
/// Put it around the navigator. It only listens in a narrow strip at each
/// edge, and only while [armed] answers true, so a device whose ROM reports
/// real progress keeps the platform's own gesture and this never sees a
/// pointer. A drag it starts reports progress to [PredictiveBack] exactly as
/// the system would, so every surface previews through one implementation.
///
/// The strip is narrower than the exclusion rect on purpose: the host excuses
/// the edge so touches get here at all, and this takes over the ones that
/// read as a back.
class PredictiveBackEdgeDetector extends StatefulWidget {
  const PredictiveBackEdgeDetector({
    super.key,
    required this.child,
    this.armed = true,
    this.edgeWidth = 24,
    this.armExtent = 200,
    this.commitAt = 0.5,
  });

  final Widget child;

  /// Whether the fallback may start a gesture. Wire this to the host's state:
  /// while it excuses the edge from the system, this must be armed, or the
  /// edge is a dead zone no one handles.
  final bool armed;

  /// How deep, in logical pixels, a touch must start from the edge.
  final double edgeWidth;

  /// How tall the strip is, centred as the host centres it; keeps the
  /// fallback inside what the platform lets an app excuse.
  final double armExtent;

  /// The progress at which letting go goes back rather than springing back.
  final double commitAt;

  @override
  State<PredictiveBackEdgeDetector> createState() =>
      _PredictiveBackEdgeDetectorState();
}

class _PredictiveBackEdgeDetectorState
    extends State<PredictiveBackEdgeDetector> {
  /// How far a thrown gesture must at least have travelled, as a share of
  /// the gesture, before its speed alone may close it.
  static const double _flickMinProgress = 0.18;

  /// Progress a second at which a release reads as a throw rather than a
  /// slow let go.
  static const double _flickProgressPerSecond = 2.4;

  int? _pointer;
  Offset _origin = Offset.zero;
  SwipeEdge _edge = SwipeEdge.left;
  double _progress = 0;
  double _lastProgress = 0;
  final Stopwatch _clock = Stopwatch();
  double _velocity = 0;
  double _width = 0;
  bool _started = false;

  /// The strip a touch has to begin in, in this detector's own coordinates.
  bool _inStrip(Offset local, Size size, TextDirection direction) {
    final fromLeft = local.dx <= widget.edgeWidth;
    final fromRight = local.dx >= size.width - widget.edgeWidth;
    if (!fromLeft && !fromRight) {
      return false;
    }
    final half = math.min(widget.armExtent, size.height) / 2;
    final centre = size.height * 0.62;
    if ((local.dy - centre).abs() > half) {
      return false;
    }
    // A right-to-left layout reads the other way; the back comes from the
    // leading edge, which is the right one there.
    _edge = direction == TextDirection.rtl
        ? (fromRight ? SwipeEdge.left : SwipeEdge.right)
        : (fromLeft ? SwipeEdge.left : SwipeEdge.right);
    return true;
  }

  void _handleDown(PointerDownEvent event, Size size, TextDirection direction) {
    if (!widget.armed || _pointer != null) {
      return;
    }
    if (!_inStrip(event.localPosition, size, direction)) {
      return;
    }
    _pointer = event.pointer;
    _origin = event.localPosition;
    _width = size.width;
    _progress = 0;
    _lastProgress = 0;
    _velocity = 0;
    _clock
      ..reset()
      ..start();
    _started = false;
  }

  void _handleMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) {
      return;
    }
    final delta = event.localPosition - _origin;
    // Only the way back counts: away from the edge it started at.
    final toward = _edge == SwipeEdge.left ? delta.dx : -delta.dx;
    if (!_started) {
      if (toward < kTouchSlop) {
        return;
      }
      if (!PredictiveBack.coordinator.startFallback(
        progress: 0,
        edge: _edge,
        touchOffset: event.position,
      )) {
        _pointer = null;
        return;
      }
      _started = true;
    }
    final span = math.max(_width * 0.5, 1.0);
    final next = ((toward - kTouchSlop) / span).clamp(0.0, 1.0);
    _track(next);
    PredictiveBack.coordinator.updateFallback(
      progress: _progress,
      touchOffset: event.position,
    );
  }

  void _track(double value) {
    final delta = _clock.elapsedMicroseconds / 1e6;
    _clock.reset();
    if (delta > 0.001) {
      _velocity = _velocity * 0.35 + ((value - _lastProgress) / delta) * 0.65;
    }
    _lastProgress = value;
    _progress = value;
  }

  void _handleUp(PointerEvent event) {
    if (event.pointer != _pointer) {
      return;
    }
    _pointer = null;
    if (!_started) {
      return;
    }
    _started = false;
    // Letting go counts as a commit when the drag has gone far enough, or
    // when it was thrown: a flick has to have gone a little way *and* be
    // travelling, so a short slow tug springs back rather than closing.
    final thrown =
        _progress >= _flickMinProgress && _velocity >= _flickProgressPerSecond;
    final commits = _progress >= widget.commitAt || thrown;
    PredictiveBack.coordinator.endFallback(committed: commits);
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) =>
          _handleDown(event, context.size ?? Size.zero, direction),
      onPointerMove: _handleMove,
      onPointerUp: _handleUp,
      onPointerCancel: _handleUp,
      child: widget.child,
    );
  }
}
