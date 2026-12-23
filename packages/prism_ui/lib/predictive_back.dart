import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart' show PredictiveBackEvent, SwipeEdge;
import 'package:flutter/widgets.dart';

/// A sample of one predictive back gesture, in this package's own units.
///
/// [progress] runs 0 (the surface at rest) to 1 (fully gone), so it is the
/// reverse of [PredictiveBackEvent.progress] and of a pushed route's
/// `animation.value`. A route driving its controller from it writes
/// `controller.value = 1 - progress`.
@immutable
class PredictiveBackSample {
  const PredictiveBackSample({
    required this.progress,
    this.velocity = 0,
    this.touchOffset,
    this.swipeEdge = SwipeEdge.left,
    this.fromSystem = true,
  });

  final double progress;

  /// How fast [progress] is changing, per second, for handing a release on.
  final double velocity;

  /// Where the finger is in global pixels, for a shared-element preview.
  final Offset? touchOffset;

  final SwipeEdge swipeEdge;

  /// Whether the system delivered this, rather than an in-app fallback.
  final bool fromSystem;

  @override
  String toString() =>
      'PredictiveBackSample(progress: $progress, velocity: $velocity)';
}

/// What one finished gesture turned out to be, for judging a ROM.
@immutable
class PredictiveBackProbe {
  const PredictiveBackProbe({
    required this.hadTouch,
    required this.updateCount,
    required this.maxProgress,
    required this.duration,
    required this.committed,
    required this.fromSystem,
  });

  /// False for a hardware or accessibility back, which never carries touch.
  final bool hadTouch;

  /// How many progress updates arrived; 0 with touch means commit-only.
  final int updateCount;

  /// The largest system progress seen, 0..1.
  final double maxProgress;

  final Duration duration;
  final bool committed;
  final bool fromSystem;

  /// `NATIVE_OK`, `COMMIT_ONLY`, `PROGRESS_STUCK_ZERO` or `IGNORED`.
  String get verdict {
    if (!fromSystem || !hadTouch) {
      return 'IGNORED';
    }
    if (updateCount == 0) {
      return 'COMMIT_ONLY';
    }
    if (maxProgress <= 0) {
      return 'PROGRESS_STUCK_ZERO';
    }
    return maxProgress > 0.02 ? 'NATIVE_OK' : 'IGNORED';
  }

  @override
  String toString() =>
      'PredictiveBackProbe($verdict, updates: $updateCount, '
      'max: $maxProgress)';
}

/// The app-wide switch and hooks for predictive back.
abstract final class PredictiveBack {
  /// Off means no surface previews a back gesture; a back still just returns.
  static bool enabled = true;

  /// Called the first time a system gesture carries real progress, so a host
  /// can stop excusing the edge from the system.
  static VoidCallback? onNativeProgress;

  /// Called after every gesture with what it turned out to be.
  static ValueChanged<PredictiveBackProbe>? onProbe;

  /// The routes the coordinator may drive.
  static final PredictiveBackCoordinator coordinator =
      PredictiveBackCoordinator._();
}

/// A surface that can preview a back gesture on itself.
///
/// A route mixes this in and the whole gesture is read for free: its
/// controller follows the finger, and a release either pops through the
/// route's own `didPop` — so its existing spring carries on from where the
/// finger left it — or springs the surface back to rest.
mixin PredictiveBackMotion<T> on ModalRoute<T> {
  bool _predictiveEnabled = true;
  bool _previewing = false;
  double _releaseVelocity = 0;
  bool Function()? _predictiveResolver;

  /// Whether this surface previews back gestures at all, e.g. from a setting.
  ///
  /// A page binding it to a setting passes a [resolver] instead, so flipping
  /// the setting applies to the very next gesture without a rebuild.
  bool get predictiveEnabled => _predictiveResolver?.call() ?? _predictiveEnabled;
  set predictiveEnabled(bool value) => _predictiveEnabled = value;

  /// Answers [predictiveEnabled] afresh, at each gesture; null goes back to
  /// the plain flag.
  void bindPredictiveEnabled(bool Function()? resolver) {
    _predictiveResolver = resolver;
  }

  /// Whether a gesture is previewing this surface right now.
  bool get predictiveInProgress => _previewing;

  /// The velocity a release handed to this route, for its own exit spring.
  double get predictiveReleaseVelocity => _releaseVelocity;

  /// Routes that already skip their own transitions answer true.
  bool get predictiveReduceMotion => false;

  /// The spring a release settles on when it does not pop.
  SpringDescription get predictiveSpring =>
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 300),
      );

  /// Whether the user could back out of this surface right now.
  bool get canPredictiveBack {
    if (!predictiveEnabled || predictiveReduceMotion) {
      return false;
    }
    final controller = this.controller;
    if (controller == null || !isCurrent || isFirst || offstage) {
      return false;
    }
    if (willHandlePopInternally ||
        popDisposition == RoutePopDisposition.doNotPop) {
      return false;
    }
    if (controller.isAnimating || controller.value < 1) {
      return false;
    }
    if (secondaryAnimation?.status == AnimationStatus.forward) {
      return false;
    }
    if (navigator?.userGestureInProgress ?? false) {
      return false;
    }
    return true;
  }

  /// Where this surface sits in a stack of nested navigators, 0 at the top
  /// level: a sheet inside a page inside the app is deeper than the page.
  int get predictiveDepth {
    var depth = 0;
    ModalRoute<dynamic> route = this;
    while (true) {
      final navigator = route.navigator;
      if (navigator == null) {
        return depth;
      }
      final outer = ModalRoute.of(navigator.context);
      if (outer == null) {
        return depth;
      }
      depth++;
      route = outer;
    }
  }

  /// Whether every navigator carrying this surface shows it on top.
  bool get isPredictiveOnTop {
    ModalRoute<dynamic> route = this;
    while (true) {
      if (!route.isCurrent) {
        return false;
      }
      final navigator = route.navigator;
      if (navigator == null) {
        return true;
      }
      final outer = ModalRoute.of(navigator.context);
      if (outer == null) {
        return true;
      }
      route = outer;
    }
  }

  @override
  void install() {
    super.install();
    PredictiveBack.coordinator._register(this);
  }

  @override
  void dispose() {
    PredictiveBack.coordinator._unregister(this);
    super.dispose();
  }

  @override
  void handleStartBackGesture({double progress = 0.0}) => predictiveStart(
    PredictiveBackSample(progress: 1 - progress),
  );

  @override
  void handleUpdateBackGestureProgress({required double progress}) =>
      predictiveUpdate(PredictiveBackSample(progress: 1 - progress));

  @override
  void handleCommitBackGesture() =>
      predictiveCommit(const PredictiveBackSample(progress: 1));

  @override
  void handleCancelBackGesture() =>
      predictiveCancel(const PredictiveBackSample(progress: 0));

  void predictiveStart(PredictiveBackSample sample) {
    _previewing = true;
    _releaseVelocity = sample.velocity;
    navigator?.didStartUserGesture();
    _applyPredictive(sample);
  }

  void predictiveUpdate(PredictiveBackSample sample) {
    if (!_previewing || !isCurrent) {
      return;
    }
    _releaseVelocity = sample.velocity;
    _applyPredictive(sample);
  }

  /// The finger let go short of the threshold: spring back to rest.
  void predictiveCancel(PredictiveBackSample sample) {
    _previewing = false;
    final velocity = _releaseVelocity;
    _releaseVelocity = 0;
    settlePredictiveBack(velocity == 0 ? sample.velocity : velocity);
    navigator?.didStopUserGesture();
  }

  /// Brings a cancelled preview back to rest. A route with springs of its own
  /// overrides this so a release feels like its other transitions.
  @protected
  void settlePredictiveBack(double velocity) {
    final controller = this.controller;
    if (controller == null || controller.value >= 1) {
      return;
    }
    controller.animateWith(
      _predictiveSettle(controller.value, 1, -velocity),
    );
  }

  /// The finger let go past the threshold: let the route pop from where the
  /// surface stands, so `didPop` carries its own spring on from there.
  void predictiveCommit(PredictiveBackSample sample) {
    _previewing = false;
    // [PredictiveBackSample.velocity] counts progress going back; a route
    // controller moves the other way, so its exit spring takes the negated
    // value or it would set off against the finger.
    _releaseVelocity = -sample.velocity;
    if (isCurrent) {
      navigator?.pop();
    }
    navigator?.didStopUserGesture();
  }

  void _applyPredictive(PredictiveBackSample sample) {
    final controller = this.controller;
    if (controller == null) {
      return;
    }
    controller.value = (1 - sample.progress).clamp(0.0, 1.0);
  }

  Simulation _predictiveSettle(double from, double to, double velocity) {
    return SpringSimulation(
      predictiveSpring,
      from,
      to,
      velocity,
      tolerance: const Tolerance(distance: 1e-3, velocity: 1e-2),
      snapToEnd: true,
    );
  }

  /// Springs to [to] from wherever the controller stands, for a route whose
  /// `didPop` would otherwise replay its exit from the start.
  @protected
  void settlePredictiveTo(double to, {double? velocity}) {
    final controller = this.controller;
    if (controller == null) {
      return;
    }
    if (predictiveReduceMotion) {
      controller.value = to;
      return;
    }
    final from = controller.value;
    if (from == to) {
      return;
    }
    controller.animateWith(
      _predictiveSettle(from, to, velocity ?? (to - from) * 9),
    );
  }
}

class _PredictiveSession {
  _PredictiveSession(this.target, {bool promoted = false})
    : clock = Stopwatch()..start(),
      // A (0, 0) / progress 0 opening frame was already consumed by the
      // pending claim, so the first real update is already the second sample.
      updates = promoted ? 1 : 0;

  final PredictiveBackMotion<dynamic> target;
  final Stopwatch clock;

  int updates = 0;
  double maxProgress = 0;
  double velocity = 0;
  double progress = 0;
  Offset? touchOffset;
  SwipeEdge edge = SwipeEdge.left;
  double _lastProgress = 0;
  double _lastAt = 0;

  void sample(PredictiveBackEvent event) {
    final at = clock.elapsedMicroseconds / Duration.microsecondsPerSecond;
    final delta = at - _lastAt;
    if (delta > 0.001 && updates > 0) {
      final instant = (progress - _lastProgress) / delta;
      // Smoothed over two frames: a ROM that repeats a value would otherwise
      // read as a hard stop and overshoot on release.
      velocity = velocity * 0.35 + instant * 0.65;
    } else {
      _lastAt = at;
      _lastProgress = progress;
    }
    _lastProgress = progress;
    _lastAt = at;
    // The system's own reading: 0 at the edge, 1 when the gesture is complete.
    progress = event.progress.clamp(0.0, 1.0);
    touchOffset = event.touchOffset;
    edge = event.swipeEdge;
    if (event.progress > maxProgress) {
      maxProgress = event.progress;
    }
    updates++;
  }
}

/// The one owner of predictive back gestures for the whole app.
///
/// The framework hands a gesture to the first observer that claims it, so a
/// single owner is the only way to prefer the innermost surface across nested
/// navigators, and to keep one route from driving a controller twice.
class PredictiveBackCoordinator with WidgetsBindingObserver {
  PredictiveBackCoordinator._() {
    WidgetsBinding.instance.addObserver(this);
  }

  final List<PredictiveBackMotion<dynamic>> _candidates = [];
  PredictiveBackMotion<dynamic>? _pendingTarget;
  Stopwatch? _pendingClock;
  _PredictiveSession? _session;
  bool _reportedNative = false;
  bool _fallback = false;

  void _register(PredictiveBackMotion<dynamic> route) {
    if (!_candidates.contains(route)) {
      _candidates.add(route);
    }
  }

  void _unregister(PredictiveBackMotion<dynamic> route) {
    _candidates.remove(route);
  }

  void _purge() {
    _candidates.removeWhere((route) => route.navigator == null);
  }

  /// The innermost surface that would actually go back, if any.
  @visibleForTesting
  PredictiveBackMotion<dynamic>? resolveTarget() {
    if (!PredictiveBack.enabled) {
      return null;
    }
    _purge();
    PredictiveBackMotion<dynamic>? best;
    var bestDepth = -1;
    for (final route in _candidates) {
      if (!route.canPredictiveBack || !route.isPredictiveOnTop) {
        continue;
      }
      final depth = route.predictiveDepth;
      if (depth >= bestDepth) {
        best = route;
        bestDepth = depth;
      }
    }
    return best;
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    // A fallback gesture owns the surfaces; a system one arriving meanwhile
    // would drive the same controller twice.
    if (_session != null || _pendingTarget != null || _fallback) {
      return false;
    }
    final target = resolveTarget();
    if (backEvent.isButtonEvent) {
      // A hardware or accessibility back carries no touch and previews
      // nothing. Some ROMs also open a real swipe with a (0, 0) / progress 0
      // frame, so this claim may still be promoted once progress arrives.
      if (target == null) {
        return false;
      }
      _pendingTarget = target;
      _pendingClock = Stopwatch()..start();
      return true;
    }
    if (target == null) {
      return false;
    }
    final session = _PredictiveSession(target)..sample(backEvent);
    _session = session;
    target.predictiveStart(_sampleOf(session));
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (_fallback) {
      return;
    }
    final pending = _pendingTarget;
    if (pending != null && _session == null) {
      if (backEvent.progress <= 0) {
        return;
      }
      if (resolveTarget() != pending) {
        _pendingTarget = null;
        _pendingClock = null;
        return;
      }
      _pendingTarget = null;
      _pendingClock = null;
      final session = _PredictiveSession(pending, promoted: true)
        ..sample(backEvent);
      _session = session;
      pending.predictiveStart(_sampleOf(session));
      return;
    }
    final session = _session;
    if (session == null) {
      return;
    }
    session.sample(backEvent);
    session.target.predictiveUpdate(_sampleOf(session));
  }

  @override
  void handleCommitBackGesture() {
    if (_fallback) {
      return;
    }
    final pending = _pendingTarget;
    if (pending != null && _session == null) {
      _pendingTarget = null;
      final clock = _pendingClock;
      _pendingClock = null;
      final navigator = pending.navigator;
      unawaited(
        navigator != null
            ? navigator.maybePop()
            : _popRoot(),
      );
      _report(
        PredictiveBackProbe(
          hadTouch: false,
          updateCount: 0,
          maxProgress: 0,
          duration: clock?.elapsed ?? Duration.zero,
          committed: true,
          fromSystem: true,
        ),
      );
      return;
    }
    final session = _session;
    _session = null;
    if (session == null) {
      unawaited(_popRoot());
      return;
    }
    session.target.predictiveCommit(_sampleOf(session));
    _report(_probeOf(session, committed: true));
  }

  @override
  void handleCancelBackGesture() {
    if (_fallback) {
      return;
    }
    if (_pendingTarget != null && _session == null) {
      _pendingTarget = null;
      _pendingClock = null;
      return;
    }
    final session = _session;
    _session = null;
    if (session == null) {
      return;
    }
    session.target.predictiveCancel(_sampleOf(session));
    _report(_probeOf(session, committed: false));
  }

  PredictiveBackSample _sampleOf(_PredictiveSession session) {
    return PredictiveBackSample(
      progress: session.progress,
      velocity: session.velocity,
      touchOffset: session.touchOffset,
      swipeEdge: session.edge,
    );
  }

  /// What the framework falls back to when no route claimed the gesture: the
  /// app-wide pop, which pops the nearest navigator or leaves the app.
  // The framework's own fallback for an unclaimed gesture is this same call;
  // it is protected only to keep it out of reach from widget code.
  // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
  Future<bool> _popRoot() => WidgetsBinding.instance.handlePopRoute();

  PredictiveBackProbe _probeOf(
    _PredictiveSession session, {
    required bool committed,
  }) {
    return PredictiveBackProbe(
      hadTouch: session.touchOffset != null,
      updateCount: math.max(0, session.updates - 1),
      maxProgress: session.maxProgress,
      duration: session.clock.elapsed,
      committed: committed,
      fromSystem: true,
    );
  }

  void _report(PredictiveBackProbe probe) {
    if (probe.verdict == 'NATIVE_OK' && !_reportedNative) {
      _reportedNative = true;
      PredictiveBack.onNativeProgress?.call();
    }
    PredictiveBack.onProbe?.call(probe);
  }

  /// For a test, forget any gesture in flight.
  @visibleForTesting
  void resetForTest() {
    _session = null;
    _pendingTarget = null;
    _pendingClock = null;
    _fallback = false;
  }

  @visibleForTesting
  int get candidateCount => _candidates.length;

  // ---- In-app fallback -------------------------------------------------
  //
  // Where the host excuses an edge from the system (`systemGestureExclusionRects`)
  // the ROM no longer dispatches a back gesture at all, so the framework never
  // reports one. These entry points let an in-app edge detector walk the very
  // same session as a system gesture would, so every surface keeps one
  // implementation and one feel.

  /// Whether a surface could take a back right now, for a detector that only
  /// wants to arm itself when there is something to go back to.
  bool get canStartFallback => _session == null && resolveTarget() != null;

  /// Starts a fallback gesture at [progress] (0 at the edge, 1 complete).
  bool startFallback({
    required double progress,
    required SwipeEdge edge,
    Offset? touchOffset,
  }) {
    if (_session != null) {
      return false;
    }
    final target = resolveTarget();
    if (target == null) {
      return false;
    }
    final session = _PredictiveSession(target)..sample(
      PredictiveBackEvent.fromMap(<String, Object?>{
        'touchOffset': <double>[
          touchOffset?.dx ?? 0,
          touchOffset?.dy ?? 0,
        ],
        'progress': progress,
        'swipeEdge': edge.index,
      }),
    );
    _session = session;
    _fallback = true;
    target.predictiveStart(_sampleOf(session));
    return true;
  }

  /// Advances a fallback gesture; ignored unless one is under way.
  void updateFallback({
    required double progress,
    Offset? touchOffset,
  }) {
    final session = _session;
    if (session == null || !_fallback) {
      return;
    }
    session.sample(
      PredictiveBackEvent.fromMap(<String, Object?>{
        'touchOffset': <double>[
          touchOffset?.dx ?? 0,
          touchOffset?.dy ?? 0,
        ],
        'progress': progress,
        'swipeEdge': session.edge.index,
      }),
    );
    session.target.predictiveUpdate(_sampleOf(session));
  }

  /// Whether a fallback gesture is in flight.
  bool get fallbackInProgress => _session != null && _fallback;

  /// Finishes a fallback gesture.
  void endFallback({required bool committed}) {
    final session = _session;
    if (session == null || !_fallback) {
      return;
    }
    _session = null;
    _fallback = false;
    if (committed) {
      session.target.predictiveCommit(_sampleOf(session));
    } else {
      session.target.predictiveCancel(_sampleOf(session));
    }
  }
}

/// Binds a page to a setting, keeping the existing per-page call sites.
///
/// The preview itself belongs to the route, so this only answers whether one
/// may run. The transform, corners and side shift it used to add now live in
/// each route, where they share the geometry of that route's own transition
/// and cannot double up with it.
class PredictiveBackHost extends StatefulWidget {
  const PredictiveBackHost({
    super.key,
    required this.child,
    this.enabled,
    this.enabledResolver,
    this.onNativeBackProgress,
  });

  final Widget child;

  /// Explicit switch; when null [enabledResolver] answers, else enabled.
  final bool? enabled;

  /// Read again whenever dependencies change, so a setting applies at once.
  final bool Function(BuildContext context)? enabledResolver;

  /// Called the first time a system gesture carries real progress.
  final VoidCallback? onNativeBackProgress;

  @override
  State<PredictiveBackHost> createState() => _PredictiveBackHostState();
}

class _PredictiveBackHostState extends State<PredictiveBackHost> {
  bool? _applied;
  bool Function(BuildContext)? _boundResolver;

  bool _resolve(BuildContext context) {
    if (widget.enabled != null) {
      return widget.enabled!;
    }
    final resolver = widget.enabledResolver;
    if (resolver != null) {
      return resolver(context);
    }
    return true;
  }

  void _apply(BuildContext context) {
    final hook = widget.onNativeBackProgress;
    if (hook != null && !identical(PredictiveBack.onNativeProgress, hook)) {
      PredictiveBack.onNativeProgress = hook;
    }
    final route = ModalRoute.of(context);
    if (route is! PredictiveBackMotion<dynamic>) {
      return;
    }
    final resolver = widget.enabledResolver;
    if (widget.enabled == null && resolver != null) {
      // Read at each gesture, so a setting flipped while the page stays put
      // applies at once, without the page rebuilding.
      if (identical(_boundResolver, resolver)) {
        return;
      }
      _applied = null;
      _boundResolver = resolver;
      route.bindPredictiveEnabled(() => resolver(context));
      return;
    }
    final value = _resolve(context);
    if (_applied == value && _boundResolver == null) {
      return;
    }
    _applied = value;
    _boundResolver = null;
    route.bindPredictiveEnabled(null);
    route.predictiveEnabled = value;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _applied = null;
    _apply(context);
  }

  @override
  void didUpdateWidget(PredictiveBackHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _applied = null;
    _apply(context);
  }

  @override
  Widget build(BuildContext context) {
    _apply(context);
    return widget.child;
  }
}
