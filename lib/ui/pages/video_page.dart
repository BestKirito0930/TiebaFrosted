import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/platform.dart';
import '../../data/media_saver.dart';
import '../../data/native_channels.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';
import '../widgets/press_scale.dart';
import '../widgets/profile_header.dart';
import '../widgets/video_seek_bar.dart';

/// 支持的播放倍速档位。
const List<double> videoPlaybackRates = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

/// 长按临时倍速目标：常规档加速到 2.0x，已处于 2.0x 时进一步加速到 3.0x。
double videoLongPressBoostRate(double baseRate) =>
    baseRate < 2.0 ? 2.0 : 3.0;

/// 格式化播放倍速标签（如 `1.0x`、`1.25x`、`2.0x`）。
String formatVideoRate(double rate) {
  if ((rate - rate.roundToDouble()).abs() < 0.01) {
    return '${rate.toStringAsFixed(1)}x';
  }
  return '${rate}x';
}

/// 贴吧内置视频播放页：
/// - 播放/暂停（含双击画面暂停/继续）、防侧滑抢占的独立拖动进度条
/// - 横向滑动画面快进/快退（带时间预览浮窗）
/// - 倍速切换（0.5x–2.0x）+ 长按画面临时 2.0x/3.0x 倍速
/// - 静音切换、横屏沉浸全屏（返回键先退全屏）、控制条自动隐藏与视频保存
class VideoPage extends StatefulWidget {
  const VideoPage({
    super.key,
    required this.videoUrl,
    this.title = '视频播放',
  });

  final String videoUrl;
  final String title;

  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  /// 当前是否已向系统申请「保持屏幕常亮」。
  ///
  /// 视频在播（含倍速 / 拖动续播）时置 true，暂停、播完、出错、离开页面
  /// 或应用退后台都置回 false，避免影响系统自动息屏（issue #38-1）。
  bool _screenOn = false;

  bool _controlsVisible = true;
  bool _scrubbing = false;
  bool _muted = false;
  bool _fullscreen = false;
  double _rate = 1.0;
  double? _boostRate;
  Timer? _hideTimer;

  // 画面横向滑动快进预览
  Duration? _gestureSeekBase;
  Duration? _gestureSeekTarget;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_init());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncScreenAwake();
    } else {
      _setScreenAwake(false);
    }
  }

  void _setScreenAwake(bool enabled) {
    if (_screenOn == enabled) return;
    _screenOn = enabled;
    unawaited(NativeChannels.setKeepScreenOn(enabled));
  }

  void _syncScreenAwake() {
    final playing = _controller?.value.isPlaying ?? false;
    _setScreenAwake(playing && _error == null && mounted);
  }

  String get _resolvedUrl => widget.videoUrl.startsWith('//')
      ? 'https:${widget.videoUrl}'
      : widget.videoUrl;

  Future<void> _openExternally() async {
    final ok = await NativeChannels.openInBrowser(_resolvedUrl);
    if (!ok && mounted) {
      showFrostedToast(context, '没有找到可用的播放器或浏览器', level: BannerLevel.error);
    }
  }

  Future<void> _init() async {
    try {
      final ctrl = VideoPlayerController.networkUrl(
        Uri.parse(_resolvedUrl),
        httpHeaders: const {
          'User-Agent': 'bdtb for Android 12.64.1.1',
          'Referer': 'https://tieba.baidu.com/',
        },
      );
      _controller = ctrl;
      await ctrl.initialize();
      ctrl.addListener(_onUpdate);
      await ctrl.play();
      if (!mounted) return;
      setState(() => _loading = false);
      _syncScreenAwake();
      _armAutoHide();
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _error = cleanError(e);
          _loading = false;
        });
        _setScreenAwake(false);
      }
    }
  }

  void _onUpdate() {
    if (!mounted) return;
    setState(() {});
    _syncScreenAwake();
  }

  void _armAutoHide() {
    _hideTimer?.cancel();
    if (_scrubbing || !(_controller?.value.isPlaying ?? false)) return;
    _hideTimer = Timer(const Duration(milliseconds: 3500), () {
      if (mounted && _controlsVisible && !_scrubbing) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) {
      _armAutoHide();
    } else {
      _hideTimer?.cancel();
    }
  }

  Future<void> _togglePlayPause() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    Haptics.selectionClick();
    if (ctrl.value.isPlaying) {
      await ctrl.pause();
      _hideTimer?.cancel();
      if (mounted && !_controlsVisible) {
        setState(() => _controlsVisible = true);
      }
    } else {
      final dur = ctrl.value.duration;
      if (dur > Duration.zero && ctrl.value.position >= dur) {
        await ctrl.seekTo(Duration.zero);
      }
      await ctrl.play();
      _armAutoHide();
    }
  }

  Future<void> _toggleMute() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    Haptics.selectionClick();
    final next = !_muted;
    setState(() => _muted = next);
    await ctrl.setVolume(next ? 0.0 : 1.0);
    _armAutoHide();
  }

  Future<void> _pickRate() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    _hideTimer?.cancel();
    final picked = await showFrostedChoices<double>(
      context,
      title: '播放倍速',
      choices: [
        for (final r in videoPlaybackRates)
          FrostedChoice(
            value: r,
            label: formatVideoRate(r),
            selected: (_rate - r).abs() < 0.01,
          ),
      ],
    );
    if (!mounted) return;
    if (picked != null) {
      setState(() => _rate = picked);
      await ctrl.setPlaybackSpeed(picked);
    }
    _armAutoHide();
  }

  void _startBoost() {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isPlaying) return;
    final target = videoLongPressBoostRate(_rate);
    Haptics.lightImpact();
    setState(() => _boostRate = target);
    unawaited(ctrl.setPlaybackSpeed(target));
  }

  void _endBoost() {
    if (_boostRate == null) return;
    setState(() => _boostRate = null);
    unawaited(_controller?.setPlaybackSpeed(_rate));
  }

  Future<void> _setFullscreen(bool enter) async {
    if (_fullscreen == enter) return;
    setState(() => _fullscreen = enter);
    if (!frostedIsDesktop) {
      if (enter) {
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        await SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.immersiveSticky,
        );
      } else {
        await _restoreSystemChrome();
      }
    }
    _armAutoHide();
  }

  Future<void> _restoreSystemChrome() async {
    if (frostedIsDesktop) return;
    try {
      await SystemChrome.setPreferredOrientations(const []);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } on Object {
      // ignore on unsupported platforms / tests
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    _setScreenAwake(false);
    if (_fullscreen) unawaited(_restoreSystemChrome());
    _controller?.removeListener(_onUpdate);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _saveVideo() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final saved = await context
          .read<MediaSaver>()
          .saveVideoFromUrl(widget.videoUrl);
      if (mounted) {
        Haptics.lightImpact();
        showFrostedToast(context, MediaSaver.savedMessage(saved, '视频已保存到相册'));
      }
    } on Object catch (e) {
      if (mounted) {
        showFrostedToast(context, cleanError(e), level: BannerLevel.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _onCanvasDragStart(DragStartDetails d) {
    final ctrl = _controller;
    if (ctrl == null || ctrl.value.duration <= Duration.zero) return;
    _hideTimer?.cancel();
    setState(() {
      _scrubbing = true;
      _gestureSeekBase = ctrl.value.position;
      _gestureSeekTarget = ctrl.value.position;
    });
  }

  void _onCanvasDragUpdate(DragUpdateDetails d, double viewportWidth) {
    final ctrl = _controller;
    final base = _gestureSeekBase;
    if (ctrl == null || base == null || viewportWidth <= 0) return;
    final totalMs = ctrl.value.duration.inMilliseconds;
    if (totalMs <= 0) return;
    // 横滑整屏对应约 90 秒（短视频则按总时长）。
    final spanMs = totalMs < 90000 ? totalMs : 90000;
    final deltaMs = (d.primaryDelta ?? 0) / viewportWidth * spanMs;
    final nextMs = ((_gestureSeekTarget ?? base).inMilliseconds + deltaMs)
        .round()
        .clamp(0, totalMs);
    setState(() => _gestureSeekTarget = Duration(milliseconds: nextMs));
  }

  void _onCanvasDragEnd() {
    final target = _gestureSeekTarget;
    setState(() {
      _scrubbing = false;
      _gestureSeekBase = null;
      _gestureSeekTarget = null;
    });
    if (target != null) unawaited(_controller?.seekTo(target));
    _armAutoHide();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final isPlaying = ctrl?.value.isPlaying ?? false;
    final duration = ctrl?.value.duration ?? Duration.zero;
    final position = _gestureSeekTarget ?? ctrl?.value.position ?? Duration.zero;

    return PopScope(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreen) {
          unawaited(_setFullscreen(false));
        }
      },
      child: PrismScaffold(
        bar: const ZeroAppBar(),
        backgroundColor: const Color(0xFF000000),
        body: ColoredBox(
          color: const Color(0xFF000000),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_loading)
                const FrostedLoading(label: '加载视频中...')
              else if (_error != null)
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FrostedEmpty(
                      title: '视频播放失败',
                      message: _error,
                      icon: FrostedGlyphs.play,
                    ),
                    if (frostedIsDesktop)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: FilledButton(
                          onPressed: () => unawaited(_openExternally()),
                          child: const Text('用系统播放器打开'),
                        ),
                      ),
                  ],
                )
              else
                LayoutBuilder(
                  builder: (context, box) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggleControls,
                    onDoubleTap: () => unawaited(_togglePlayPause()),
                    onLongPressStart: (_) => _startBoost(),
                    onLongPressEnd: (_) => _endBoost(),
                    onLongPressCancel: _endBoost,
                    onHorizontalDragStart: _onCanvasDragStart,
                    onHorizontalDragUpdate: (d) =>
                        _onCanvasDragUpdate(d, box.maxWidth),
                    onHorizontalDragEnd: (_) => _onCanvasDragEnd(),
                    onHorizontalDragCancel: _onCanvasDragEnd,
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: ctrl!.value.aspectRatio > 0
                            ? ctrl.value.aspectRatio
                            : 16 / 9,
                        child: VideoPlayer(ctrl),
                      ),
                    ),
                  ),
                ),

              // 长按倍速提示胶囊
              if (_boostRate != null)
                Positioned(
                  top: top + 58,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: const ShapeDecoration(
                        color: Color(0xAA000000),
                        shape: AppShape.full,
                      ),
                      child: Text(
                        '${formatVideoRate(_boostRate!)} 倍速播放中',
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(
                              color: const Color(0xFFFFFFFF),
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  ),
                ),

              // 横向滑动快进/快退时间预览浮窗
              if (_gestureSeekTarget != null)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: ShapeDecoration(
                      color: const Color(0xBB000000),
                      shape: AppShape.all(context.corner(AppCorner.md)),
                    ),
                    child: Text(
                      '${_fmt(_gestureSeekTarget!)} / ${_fmt(duration)}',
                      style: AppTextStyle.headline
                          .of(context)
                          .toTabular
                          .copyWith(
                            color: const Color(0xFFFFFFFF),
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ),

              // 顶部浮层控制条（返回 / 标题 / 外部打开 / 保存）
              Positioned(
                left: 12,
                right: 12,
                top: top + 8,
                child: IgnorePointer(
                  ignoring: !_controlsVisible && !_loading && _error == null,
                  child: AnimatedOpacity(
                    opacity: (_controlsVisible || _loading || _error != null)
                        ? 1
                        : 0,
                    duration: context.disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    child: Row(
                      children: [
                        _OverlayIconPill(
                          glyph: Glyphs.chevronBack,
                          tooltip: _fullscreen ? '退出全屏' : '返回',
                          onPressed: () {
                            if (_fullscreen) {
                              unawaited(_setFullscreen(false));
                            } else {
                              Navigator.of(context).maybePop();
                            }
                          },
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.subheadline
                                .of(context)
                                .copyWith(
                                  color: const Color(0xFFFFFFFF),
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        if (frostedIsDesktop) ...[
                          _OverlayIconPill(
                            glyph: FrostedGlyphs.openExternal,
                            tooltip: '用系统播放器打开',
                            onPressed: () => unawaited(_openExternally()),
                          ),
                          const SizedBox(width: 8),
                        ],
                        _OverlayIconPill(
                          glyph: FrostedGlyphs.download,
                          tooltip: '保存视频',
                          busy: _saving,
                          onPressed: _saving ? null : _saveVideo,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 底部浮层控制栏
              if (!_loading && _error == null && ctrl != null)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: bottom + 12,
                  child: IgnorePointer(
                    ignoring: !_controlsVisible,
                    child: AnimatedOpacity(
                      opacity: _controlsVisible ? 1 : 0,
                      duration: context.disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                        decoration: ShapeDecoration(
                          color: const Color(0x99000000),
                          shape: AppShape.all(context.corner(AppCorner.lg)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            VideoSeekBar(
                              position: position,
                              duration: duration,
                              onSeek: (target) => unawaited(ctrl.seekTo(target)),
                              onScrubChanged: (active) {
                                setState(() => _scrubbing = active);
                                if (active) {
                                  _hideTimer?.cancel();
                                } else {
                                  _armAutoHide();
                                }
                              },
                            ),
                            Row(
                              children: [
                                PressScale(
                                  scale: 0.92,
                                  child: IconButton(
                                    key: const ValueKey('video-play-toggle'),
                                    onPressed: () =>
                                        unawaited(_togglePlayPause()),
                                    tooltip: isPlaying ? '暂停' : '播放',
                                    icon: GlyphIcon(
                                      isPlaying
                                          ? FrostedGlyphs.pause
                                          : FrostedGlyphs.play,
                                      size: 20,
                                      color: const Color(0xFFFFFFFF),
                                    ),
                                  ),
                                ),
                                Text(
                                  '${_fmt(position)} / ${_fmt(duration)}',
                                  style: AppTextStyle.caption1
                                      .of(context)
                                      .toTabular
                                      .copyWith(color: const Color(0xE6FFFFFF)),
                                ),
                                const Spacer(),
                                PressScale(
                                  scale: 0.92,
                                  child: FrostedTapSurface(
                                    key: const ValueKey('video-rate-button'),
                                    onPressed: () => unawaited(_pickRate()),
                                    pill: true,
                                    fill: const Color(0x33FFFFFF),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      child: Text(
                                        formatVideoRate(_rate),
                                        style: AppTextStyle.caption1
                                            .of(context)
                                            .toTabular
                                            .copyWith(
                                              color: const Color(0xFFFFFFFF),
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                PressScale(
                                  scale: 0.92,
                                  child: IconButton(
                                    key: const ValueKey('video-mute-button'),
                                    onPressed: () => unawaited(_toggleMute()),
                                    tooltip: _muted ? '取消静音' : '静音',
                                    icon: GlyphIcon(
                                      _muted
                                          ? FrostedGlyphs.volumeOff
                                          : FrostedGlyphs.volumeOn,
                                      size: 19,
                                      color: const Color(0xFFFFFFFF),
                                    ),
                                  ),
                                ),
                                PressScale(
                                  scale: 0.92,
                                  child: IconButton(
                                    key: const ValueKey(
                                      'video-fullscreen-button',
                                    ),
                                    onPressed: () =>
                                        unawaited(_setFullscreen(!_fullscreen)),
                                    tooltip: _fullscreen ? '退出全屏' : '全屏播放',
                                    icon: GlyphIcon(
                                      _fullscreen
                                          ? FrostedGlyphs.fullscreenExit
                                          : FrostedGlyphs.fullscreen,
                                      size: 19,
                                      color: const Color(0xFFFFFFFF),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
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
  }

  String _fmt(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    final mm = m.toString().padLeft(h > 0 ? 2 : 1, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }
}

class _OverlayIconPill extends StatelessWidget {
  const _OverlayIconPill({
    required this.glyph,
    required this.tooltip,
    this.busy = false,
    this.onPressed,
  });

  final Glyph glyph;
  final String tooltip;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      scale: 0.92,
      enabled: onPressed != null,
      child: Semantics(
        button: true,
        label: tooltip,
        child: FrostedTapSurface(
          onPressed: onPressed,
          pill: true,
          fill: const Color(0x66000000),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: busy
                ? const ActivityIndicator(size: 18, color: Color(0xFFFFFFFF))
                : GlyphIcon(
                    glyph,
                    size: 20,
                    color: const Color(0xFFFFFFFF),
                  ),
          ),
        ),
      ),
    );
  }
}
