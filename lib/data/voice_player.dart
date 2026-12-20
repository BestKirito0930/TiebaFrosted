import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

/// 贴吧楼层 / 私信语音音频直链（与 TiebaLite `VoiceContentRender` 一致）。
String tiebaVoiceUrl(String md5) {
  final clean = md5.trim();
  if (clean.isEmpty) return '';
  if (clean.startsWith('http://') || clean.startsWith('https://')) {
    return clean;
  }
  if (clean.startsWith('//')) return 'https:$clean';
  return 'https://tiebac.baidu.com/c/p/voice?voice_md5=${Uri.encodeComponent(clean)}&play_from=pb_voice_play';
}

enum VoicePlayState { idle, loading, playing, paused, error }

/// 单通道语音音频抽象，方便单测注入替身而不依赖原生播放器。
abstract class VoiceAudioHandle {
  Future<void> initialize();
  Future<void> play();
  Future<void> pause();
  Future<void> seekTo(Duration position);
  Future<void> dispose();
  void addListener(VoidCallback listener);
  void removeListener(VoidCallback listener);

  Duration get position;
  Duration get duration;
  bool get isPlaying;
  bool get hasError;
  String? get errorDescription;
}

class _VideoPlayerAudioHandle implements VoiceAudioHandle {
  _VideoPlayerAudioHandle(String url)
    : _controller = VideoPlayerController.networkUrl(
        Uri.parse(url),
        httpHeaders: const {
          'User-Agent': 'bdtb for Android 12.64.1.1',
          'Referer': 'https://tieba.baidu.com/',
        },
      );

  final VideoPlayerController _controller;

  @override
  Future<void> initialize() => _controller.initialize();

  @override
  Future<void> play() => _controller.play();

  @override
  Future<void> pause() => _controller.pause();

  @override
  Future<void> seekTo(Duration position) => _controller.seekTo(position);

  @override
  Future<void> dispose() => _controller.dispose();

  @override
  void addListener(VoidCallback listener) => _controller.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _controller.removeListener(listener);

  @override
  Duration get position => _controller.value.position;

  @override
  Duration get duration => _controller.value.duration;

  @override
  bool get isPlaying => _controller.value.isPlaying;

  @override
  bool get hasError => _controller.value.hasError;

  @override
  String? get errorDescription => _controller.value.errorDescription;
}

typedef VoiceHandleFactory = VoiceAudioHandle Function(String url);

/// 全局单实例语音播放中枢：同一时间只播一条语音，切换新语音自动停掉上一条。
///
/// 底层复用项目已有的 `video_player`（Android ExoPlayer / iOS AVPlayer / Windows
/// Media Foundation），零新增原生依赖。
class VoicePlayerCenter extends ChangeNotifier {
  VoicePlayerCenter({VoiceHandleFactory? handleFactory})
    : _handleFactory = handleFactory ?? _defaultFactory;

  static final VoicePlayerCenter instance = VoicePlayerCenter();

  static VoiceAudioHandle _defaultFactory(String url) =>
      _VideoPlayerAudioHandle(url);

  final VoiceHandleFactory _handleFactory;

  VoiceAudioHandle? _handle;
  String _activeUrl = '';
  VoicePlayState _state = VoicePlayState.idle;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String? _errorMessage;
  int _epoch = 0;

  String get activeUrl => _activeUrl;
  VoicePlayState get state => _state;
  Duration get position => _position;
  Duration get duration => _duration;
  String? get errorMessage => _errorMessage;

  VoicePlayState stateFor(String url) =>
      _activeUrl == url ? _state : VoicePlayState.idle;

  Duration positionFor(String url) =>
      _activeUrl == url ? _position : Duration.zero;

  Duration durationFor(String url, {int fallbackDurationMs = 0}) {
    if (_activeUrl == url && _duration > Duration.zero) return _duration;
    return Duration(milliseconds: fallbackDurationMs.clamp(0, 1 << 30));
  }

  /// 点按语音条：
  /// - 同一条正在播 → 暂停；
  /// - 同一条已暂停 → 继续；
  /// - 其它条目或空闲 → 停掉旧条并加载播放新条。
  Future<void> toggle(String url, {int fallbackDurationMs = 0}) async {
    final clean = url.trim();
    if (clean.isEmpty) return;

    if (_activeUrl == clean && _handle != null) {
      if (_state == VoicePlayState.playing) {
        await _handle!.pause();
        _state = VoicePlayState.paused;
        notifyListeners();
        return;
      }
      if (_state == VoicePlayState.paused) {
        if (_duration > Duration.zero && _position >= _duration) {
          await _handle!.seekTo(Duration.zero);
        }
        await _handle!.play();
        _state = VoicePlayState.playing;
        notifyListeners();
        return;
      }
    }

    await _start(clean, fallbackDurationMs: fallbackDurationMs);
  }

  Future<void> _start(String url, {int fallbackDurationMs = 0}) async {
    final token = ++_epoch;
    await _disposeHandle();

    _activeUrl = url;
    _state = VoicePlayState.loading;
    _position = Duration.zero;
    _duration = Duration(milliseconds: fallbackDurationMs.clamp(0, 1 << 30));
    _errorMessage = null;
    notifyListeners();

    final handle = _handleFactory(url);
    _handle = handle;
    try {
      await handle.initialize();
      if (_epoch != token) {
        await handle.dispose();
        return;
      }
      handle.addListener(_onHandleTick);
      if (handle.duration > Duration.zero) {
        _duration = handle.duration;
      }
      await handle.play();
      if (_epoch != token) {
        handle.removeListener(_onHandleTick);
        await handle.dispose();
        return;
      }
      _state = VoicePlayState.playing;
      notifyListeners();
    } on Object catch (e) {
      if (_epoch != token) return;
      await _disposeHandle();
      _state = VoicePlayState.error;
      _errorMessage = '语音播放失败：$e';
      notifyListeners();
    }
  }

  void _onHandleTick() {
    final h = _handle;
    if (h == null) return;
    if (h.hasError) {
      _state = VoicePlayState.error;
      _errorMessage = h.errorDescription ?? '语音解码失败';
      notifyListeners();
      return;
    }
    _position = h.position;
    if (h.duration > Duration.zero) _duration = h.duration;

    final finished =
        _duration > Duration.zero &&
        !h.isPlaying &&
        _position >= _duration - const Duration(milliseconds: 120);
    if (finished && _state == VoicePlayState.playing) {
      _state = VoicePlayState.idle;
      _position = Duration.zero;
      unawaited(h.seekTo(Duration.zero));
    } else if (h.isPlaying && _state != VoicePlayState.playing) {
      _state = VoicePlayState.playing;
    }
    notifyListeners();
  }

  Future<void> stop() async {
    _epoch++;
    await _disposeHandle();
    _activeUrl = '';
    _state = VoicePlayState.idle;
    _position = Duration.zero;
    _duration = Duration.zero;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> _disposeHandle() async {
    final prev = _handle;
    _handle = null;
    if (prev == null) return;
    prev.removeListener(_onHandleTick);
    try {
      await prev.pause();
    } on Object {
      // ignore
    }
    try {
      await prev.dispose();
    } on Object {
      // ignore
    }
  }
}
