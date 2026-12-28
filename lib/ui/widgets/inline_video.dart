import 'dart:async';

import 'package:flutter/rendering.dart' show RenderAbstractViewport, RenderBox;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:video_player/video_player.dart';

import 'glyphs.dart';
import 'remote_image.dart';

/// 与全屏播放器（video_page.dart）一致的贴吧视频请求头。
const Map<String, String> inlineVideoHeaders = {
  'User-Agent': 'bdtb for Android 12.64.1.1',
  'Referer': 'https://tieba.baidu.com/',
};

/// 把贴吧接口里可能出现的 `//` 协议相对地址补全为 https，并过滤非 http(s) 地址。
String resolveInlineVideoUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final normalized = trimmed.startsWith('//') ? 'https:$trimmed' : trimmed;
  final uri = Uri.tryParse(normalized);
  if (uri == null) return '';
  if (uri.scheme != 'http' && uri.scheme != 'https') return '';
  if (uri.host.isEmpty) return '';
  return normalized;
}

/// 信息流内联视频的底层播放句柄抽象：生产走 `video_player`，测试可注入替身。
abstract class InlineVideoHandle {
  Future<void> initialize();
  Future<void> play();
  Future<void> pause();
  Future<void> setVolume(double volume);
  Future<void> seekTo(Duration position);
  Future<void> dispose();
  void addListener(VoidCallback listener);
  void removeListener(VoidCallback listener);
  bool get isInitialized;
  bool get isPlaying;
  bool get hasError;
  String? get errorDescription;
  Duration get position;
  Duration get duration;
  Widget buildView();
}

typedef InlineVideoHandleFactory = InlineVideoHandle Function(String url);

InlineVideoHandle _defaultInlineVideoHandleFactory(String url) =>
    _VideoPlayerInlineHandle(url);

class _VideoPlayerInlineHandle implements InlineVideoHandle {
  _VideoPlayerInlineHandle(String url)
    : _controller = VideoPlayerController.networkUrl(
        Uri.parse(url),
        httpHeaders: inlineVideoHeaders,
      );

  final VideoPlayerController _controller;
  bool _initializeSucceeded = false;

  @override
  Future<void> initialize() async {
    await _controller.initialize();
    _initializeSucceeded = true;
  }

  @override
  Future<void> play() => _controller.play();

  @override
  Future<void> pause() => _controller.pause();

  @override
  Future<void> setVolume(double volume) => _controller.setVolume(volume);

  @override
  Future<void> seekTo(Duration position) => _controller.seekTo(position);

  @override
  Future<void> dispose() async {
    // 插件缺失时 initialize() 可能在 platform 创建 player 之前就抛错，
    // 此时 VideoPlayerController 内部的 _creatingCompleter 永远不会完成，
    // 直接 await dispose() 会挂住；失败路径改为不等待地清理，保证卸载不卡住。
    if (!_initializeSucceeded) {
      unawaited(() async {
        try {
          await _controller.dispose();
        } on Object {
          // 忽略：插件不可用或已经释放。
        }
      }());
      return;
    }
    try {
      await _controller.dispose();
    } on Object {
      // 忽略：播放器可能已被底层释放。
    }
  }

  @override
  void addListener(VoidCallback listener) => _controller.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _controller.removeListener(listener);

  @override
  bool get isInitialized => _controller.value.isInitialized;

  @override
  bool get isPlaying => _controller.value.isPlaying;

  @override
  bool get hasError => _controller.value.hasError;

  @override
  String? get errorDescription => _controller.value.errorDescription;

  @override
  Duration get position => _controller.value.position;

  @override
  Duration get duration => _controller.value.duration;

  @override
  Widget buildView() {
    final value = _controller.value;
    if (!value.isInitialized ||
        value.size.width <= 0 ||
        value.size.height <= 0) {
      return const SizedBox.shrink();
    }
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: value.size.width,
        height: value.size.height,
        child: VideoPlayer(_controller),
      ),
    );
  }
}

/// 全局内联视频仲裁：同一时间只允许一个信息流视频出声播放。
///
/// 新视频开始播放前会通过 [claim] 让上一个视频暂停，但不会销毁对方的控制器；
/// 被暂停的一方滚动离开后会正常释放。
class InlineVideoPlaybackCoordinator {
  InlineVideoPlaybackCoordinator();

  static final InlineVideoPlaybackCoordinator instance =
      InlineVideoPlaybackCoordinator();

  Object? _activeOwner;
  VoidCallback? _pauseActive;

  Object? get activeOwner => _activeOwner;

  bool isActive(Object owner) => identical(_activeOwner, owner);

  void claim(Object owner, VoidCallback pause) {
    if (identical(_activeOwner, owner)) {
      _pauseActive = pause;
      return;
    }
    final previousPause = _pauseActive;
    _activeOwner = owner;
    _pauseActive = pause;
    previousPause?.call();
  }

  void release(Object owner) {
    if (!identical(_activeOwner, owner)) return;
    _activeOwner = null;
    _pauseActive = null;
  }
}

/// 信息流卡片里的内联视频预览。
///
/// - 默认静音，进入视口且被 TickerMode/Visibility/当前路由允许时自动播放；
/// - 滚动离屏、切到后台、离开路由或销毁时暂停并释放控制器；
/// - 点击画面切换播放/暂停，不触发外层卡片跳转；右上/右下按钮独立处理静音与进入详情；
/// - 插件缺失或初始化失败时退回封面，点击走 [onOpenDetail]，不会抛异常。
class InlineVideo extends StatefulWidget {
  const InlineVideo({
    super.key,
    required this.url,
    this.thumbnailUrl = '',
    this.aspectRatio = 16 / 9,
    this.durationSeconds = 0,
    this.muted = true,
    this.autoPlay = true,
    this.onOpenDetail,
    this.handleFactory,
    this.coordinator,
  });

  final String url;
  final String thumbnailUrl;
  final double aspectRatio;
  final int durationSeconds;
  final bool muted;
  final bool autoPlay;
  final VoidCallback? onOpenDetail;
  final InlineVideoHandleFactory? handleFactory;
  final InlineVideoPlaybackCoordinator? coordinator;

  /// 测试钩子：让通过 ThreadCard/列表桥接的用例也能注入替身播放器。
  @visibleForTesting
  static InlineVideoHandleFactory? debugHandleFactory;

  @override
  State<InlineVideo> createState() => _InlineVideoState();
}

class _InlineVideoState extends State<InlineVideo> with WidgetsBindingObserver {
  static const double _visibleFraction = 0.5;

  final Object _owner = Object();
  InlineVideoHandle? _handle;
  ScrollPosition? _scroll;
  ModalRoute<dynamic>? _route;
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;
  bool _visible = false;
  bool _userPaused = false;
  bool _muted = true;
  bool _initializing = false;
  bool _evaluateScheduled = false;
  String? _error;
  int _generation = 0;

  InlineVideoPlaybackCoordinator get _coordinator =>
      widget.coordinator ?? InlineVideoPlaybackCoordinator.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _muted = widget.muted;
    _userPaused = !widget.autoPlay;
    _lifecycle =
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (!identical(position, _scroll)) {
      _scroll?.removeListener(_onScroll);
      _scroll = position;
      _scroll?.addListener(_onScroll);
    }
    final route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      _route?.animation?.removeListener(_onRouteChanged);
      _route?.secondaryAnimation?.removeListener(_onRouteChanged);
      _route = route;
      _route?.animation?.addListener(_onRouteChanged);
      _route?.secondaryAnimation?.addListener(_onRouteChanged);
    }
    _scheduleEvaluate();
  }

  @override
  void didUpdateWidget(covariant InlineVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    var forceEvaluate = false;
    if (oldWidget.url != widget.url ||
        oldWidget.handleFactory != widget.handleFactory) {
      _resetHandle(resetUserPaused: !widget.autoPlay);
      forceEvaluate = true;
    }
    if (oldWidget.muted != widget.muted) {
      _muted = widget.muted;
      unawaited(_applyVolume());
    }
    if (oldWidget.autoPlay != widget.autoPlay) {
      _userPaused = !widget.autoPlay;
      forceEvaluate = true;
    }
    final oldCoordinator =
        oldWidget.coordinator ?? InlineVideoPlaybackCoordinator.instance;
    if (!identical(oldCoordinator, _coordinator)) {
      oldCoordinator.release(_owner);
      if (_handle?.isPlaying ?? false) {
        _coordinator.claim(_owner, _pauseForPeer);
      }
    }
    _scheduleEvaluate(force: forceEvaluate);
  }

  void _resetHandle({required bool resetUserPaused}) {
    _generation++;
    _initializing = false;
    final handle = _handle;
    _handle = null;
    _coordinator.release(_owner);
    if (handle != null) {
      handle.removeListener(_onHandleChanged);
      unawaited(_releaseHandle(handle));
    }
    _error = null;
    if (resetUserPaused) _userPaused = !widget.autoPlay;
  }

  void _onScroll() => _scheduleEvaluate();

  void _onRouteChanged() => _scheduleEvaluate();

  bool _forceEvaluate = false;

  void _scheduleEvaluate({bool force = false}) {
    if (force) _forceEvaluate = true;
    if (_evaluateScheduled) return;
    _evaluateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _evaluateScheduled = false;
      final forceNow = _forceEvaluate;
      _forceEvaluate = false;
      if (!mounted) return;
      _evaluateVisibility(force: forceNow);
    });
  }

  bool _computeVisible() {
    if (!mounted || _lifecycle != AppLifecycleState.resumed) return false;
    if (!TickerMode.valuesOf(context).enabled) return false;
    if (!Visibility.of(context)) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return false;
    }
    final selfRect =
        renderObject.localToGlobal(Offset.zero) & renderObject.size;
    if (selfRect.width <= 0 || selfRect.height <= 0) return false;
    final view = View.of(context);
    final screenRect =
        Offset.zero &
        (MediaQuery.maybeSizeOf(context) ??
            view.physicalSize / view.devicePixelRatio);
    var clipRect = screenRect;
    final viewport = RenderAbstractViewport.maybeOf(renderObject);
    final RenderBox? viewportBox = viewport is RenderBox
        ? viewport as RenderBox
        : null;
    if (viewportBox != null && viewportBox.attached && viewportBox.hasSize) {
      clipRect = clipRect.intersect(
        viewportBox.localToGlobal(Offset.zero) & viewportBox.size,
      );
    }
    if (clipRect.isEmpty) return false;
    final visibleRect = selfRect.intersect(clipRect);
    if (visibleRect.isEmpty) return false;
    final ratio =
        (visibleRect.width * visibleRect.height) /
        (selfRect.width * selfRect.height);
    return ratio >= _visibleFraction;
  }

  void _evaluateVisibility({bool force = false}) {
    final visible = _computeVisible();
    if (visible == _visible && !force) return;
    _visible = visible;
    unawaited(_applyVisibility());
  }

  Future<void> _applyVisibility() async {
    if (!mounted) return;
    if (!_visible) {
      await _pauseAndRelease();
      return;
    }
    if (_userPaused) {
      await _pauseForUser();
      return;
    }
    if (_error != null) return;
    await _ensurePlaying();
  }

  Future<void> _applyVolume() async {
    final handle = _handle;
    if (handle == null || !handle.isInitialized) return;
    try {
      await handle.setVolume(_muted ? 0.0 : 1.0);
    } on Object {
      // 静音设置失败不影响画面播放。
    }
  }

  Future<void> _ensurePlaying() async {
    if (!mounted || !_visible || _userPaused) return;
    final existing = _handle;
    if (existing != null) {
      if (!existing.isInitialized) return;
      final gen = _generation;
      _coordinator.claim(_owner, _pauseForPeer);
      try {
        if (existing.duration > Duration.zero &&
            existing.position >= existing.duration) {
          await existing.seekTo(Duration.zero);
        }
        await existing.setVolume(_muted ? 0.0 : 1.0);
        await existing.play();
      } on Object catch (e) {
        if (!mounted || gen != _generation) return;
        await _handleFailure(existing, e);
        return;
      }
      if (mounted) setState(() {});
      return;
    }
    if (_initializing) return;
    final resolved = resolveInlineVideoUrl(widget.url);
    if (resolved.isEmpty) return;
    final gen = _generation;
    _initializing = true;
    setState(() {});
    InlineVideoHandle handle;
    try {
      final factory =
          widget.handleFactory ??
          InlineVideo.debugHandleFactory ??
          _defaultInlineVideoHandleFactory;
      handle = factory(resolved);
    } on Object catch (e) {
      _initializing = false;
      if (mounted) setState(() => _error = _describeError(e));
      return;
    }
    _handle = handle;
    handle.addListener(_onHandleChanged);
    try {
      await handle.initialize();
      if (!mounted || gen != _generation || !identical(_handle, handle)) {
        handle.removeListener(_onHandleChanged);
        return;
      }
      await handle.setVolume(_muted ? 0.0 : 1.0);
      if (!mounted || gen != _generation || !identical(_handle, handle)) {
        handle.removeListener(_onHandleChanged);
        return;
      }
      _coordinator.claim(_owner, _pauseForPeer);
      if (_visible && !_userPaused) {
        await handle.play();
      }
      if (mounted && gen == _generation && identical(_handle, handle)) {
        setState(() {
          _initializing = false;
          _error = null;
        });
      }
    } on Object catch (e) {
      if (!mounted || gen != _generation || !identical(_handle, handle)) {
        handle.removeListener(_onHandleChanged);
        return;
      }
      _initializing = false;
      _handle = null;
      handle.removeListener(_onHandleChanged);
      _coordinator.release(_owner);
      setState(() => _error = _describeError(e));
      await _releaseHandle(handle);
    }
  }

  Future<void> _handleFailure(InlineVideoHandle handle, Object error) async {
    if (identical(_handle, handle)) {
      _handle = null;
      handle.removeListener(_onHandleChanged);
    }
    _coordinator.release(_owner);
    if (mounted) {
      setState(() {
        _initializing = false;
        _error = _describeError(error);
      });
    }
    await _releaseHandle(handle);
  }

  void _onHandleChanged() {
    if (!mounted) return;
    final handle = _handle;
    if (handle == null) return;
    if (handle.hasError) {
      _generation++;
      _initializing = false;
      _handle = null;
      handle.removeListener(_onHandleChanged);
      _coordinator.release(_owner);
      unawaited(_releaseHandle(handle));
      setState(() => _error = handle.errorDescription ?? '视频播放失败');
      return;
    }
    setState(() {});
  }

  void _pauseForPeer() {
    final handle = _handle;
    if (handle == null || !handle.isPlaying) return;
    unawaited(() async {
      try {
        await handle.pause();
      } on Object {
        // 忽略暂停失败。
      }
      if (mounted) setState(() {});
    }());
  }

  Future<void> _pauseAndRelease() async {
    _generation++;
    _initializing = false;
    final handle = _handle;
    _handle = null;
    _coordinator.release(_owner);
    if (handle != null) {
      handle.removeListener(_onHandleChanged);
      await _releaseHandle(handle);
    }
    if (mounted) setState(() {});
  }

  Future<void> _releaseHandle(InlineVideoHandle handle) async {
    try {
      if (handle.isPlaying) await handle.pause();
    } on Object {
      // 忽略暂停失败，继续尝试释放。
    }
    try {
      await handle.dispose();
    } on Object {
      // 忽略释放失败，保证列表卸载不被播放器异常打断。
    }
  }

  Future<void> _pauseForUser() async {
    final handle = _handle;
    if (handle == null) return;
    try {
      await handle.pause();
    } on Object {
      // 忽略暂停失败。
    }
    if (mounted) setState(() {});
  }

  void _onTapVideo() {
    if (_error != null) {
      if (widget.onOpenDetail != null) {
        Haptics.selectionClick();
        widget.onOpenDetail!();
      } else {
        setState(() => _error = null);
        _userPaused = false;
        if (_visible) {
          unawaited(_ensurePlaying());
        } else {
          _scheduleEvaluate();
        }
      }
      return;
    }
    if (resolveInlineVideoUrl(widget.url).isEmpty) {
      widget.onOpenDetail?.call();
      return;
    }
    Haptics.selectionClick();
    final handle = _handle;
    if (!_userPaused && (handle?.isPlaying ?? false)) {
      _userPaused = true;
      _coordinator.release(_owner);
      setState(() {});
      unawaited(_pauseForUser());
      return;
    }
    if (!_userPaused && _initializing) {
      _userPaused = true;
      setState(() {});
      return;
    }
    _userPaused = false;
    setState(() {});
    unawaited(_ensurePlaying());
  }

  void _toggleMute() {
    Haptics.selectionClick();
    setState(() => _muted = !_muted);
    unawaited(_applyVolume());
  }

  void _openDetail() {
    Haptics.selectionClick();
    unawaited(_pauseAndRelease());
    widget.onOpenDetail?.call();
  }

  String _describeError(Object error) {
    if (error is MissingPluginException || error is UnimplementedError) {
      return '当前环境不支持内联播放';
    }
    return '视频暂时无法播放';
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    if (state != AppLifecycleState.resumed) {
      // 退后台/切 inactive 时紧接着会停帧，等不到 post-frame 回调：直接立即停播释放。
      if (_visible || _handle != null) {
        _visible = false;
        unawaited(_pauseAndRelease());
      }
      return;
    }
    _scheduleEvaluate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll?.removeListener(_onScroll);
    _route?.animation?.removeListener(_onRouteChanged);
    _route?.secondaryAnimation?.removeListener(_onRouteChanged);
    _generation++;
    _initializing = false;
    final handle = _handle;
    _handle = null;
    _coordinator.release(_owner);
    if (handle != null) {
      handle.removeListener(_onHandleChanged);
      unawaited(_releaseHandle(handle));
    }
    super.dispose();
  }

  String _formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    final remain = seconds % 60;
    return '$minutes:${remain.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final radius = context.corner(AppCorner.md);
    final handle = _handle;
    final initialized =
        handle != null && handle.isInitialized && _error == null;
    final playing = initialized && handle.isPlaying;
    final waiting = _initializing && _error == null;
    final aspectRatio = widget.aspectRatio > 0 && widget.aspectRatio.isFinite
        ? widget.aspectRatio
        : 16 / 9;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: GestureDetector(
          key: const ValueKey('inline-video-surface'),
          behavior: HitTestBehavior.opaque,
          onTap: _onTapVideo,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Color(0xFF101114)),
              if (widget.thumbnailUrl.trim().isNotEmpty)
                RemoteImage(
                  url: widget.thumbnailUrl,
                  cacheWidth: 768,
                  fit: BoxFit.cover,
                ),
              if (initialized) Positioned.fill(child: handle.buildView()),
              if (!playing) const ColoredBox(color: Color(0x3D000000)),
              if (!playing)
                Center(
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: const ShapeDecoration(
                      color: Color(0x99000000),
                      shape: AppShape.full,
                    ),
                    child: waiting
                        ? const ActivityIndicator(
                            size: 20,
                            color: Color(0xFFFFFFFF),
                          )
                        : const GlyphIcon(
                            FrostedGlyphs.play,
                            size: 22,
                            color: Color(0xFFFFFFFF),
                          ),
                  ),
                ),
              if (widget.durationSeconds > 0 && !playing)
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: const ShapeDecoration(
                      color: Color(0x99000000),
                      shape: AppShape.xs,
                    ),
                    child: Text(
                      _formatDuration(widget.durationSeconds),
                      style: const TextStyle(
                        color: Color(0xFFFFFFFF),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: 6,
                bottom: 6,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _InlineVideoButton(
                      key: const ValueKey('inline-video-mute'),
                      label: _muted ? '取消静音' : '静音',
                      glyph: _muted
                          ? FrostedGlyphs.volumeOff
                          : FrostedGlyphs.volumeOn,
                      onTap: _toggleMute,
                    ),
                    if (widget.onOpenDetail != null) ...[
                      const SizedBox(width: 6),
                      _InlineVideoButton(
                        key: const ValueKey('inline-video-open'),
                        label: '进入详情',
                        glyph: FrostedGlyphs.fullscreen,
                        onTap: _openDetail,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineVideoButton extends StatelessWidget {
  const _InlineVideoButton({
    super.key,
    required this.label,
    required this.glyph,
    required this.onTap,
  });

  final String label;
  final Glyph glyph;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: const ShapeDecoration(
            color: Color(0x99000000),
            shape: AppShape.full,
          ),
          child: GlyphIcon(glyph, size: 16, color: const Color(0xFFFFFFFF)),
        ),
      ),
    );
  }
}
