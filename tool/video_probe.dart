// Windows 视频播放的运行时探针。
//
// `video_player` 本身没有 Windows 实现，靠 `video_player_win`（Media Foundation）
// 顶上；能不能播只取决于本机装没装对应解码器，widget 测试验不出来。
//
// 用法：
//   flutter run -d windows -t tool/video_probe.dart
//   flutter run -d windows -t tool/video_probe.dart --dart-define=PROBE_VIDEO_URL=<url>
//
// 判据：initialize 成功 + 位置真的在往前走（isPlaying 偶尔为假也能播）。

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

const String _defaultUrl = 'https://media.w3.org/2010/05/sintel/trailer.mp4';
const String _url = String.fromEnvironment(
  'PROBE_VIDEO_URL',
  defaultValue: _defaultUrl,
);

void _log(String message) => stdout.writeln('[VIDEO-PROBE] $message');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Directionality(
    textDirection: TextDirection.ltr,
    child: _ProbeView(),
  ));
}

class _ProbeView extends StatefulWidget {
  const _ProbeView();

  @override
  State<_ProbeView> createState() => _ProbeViewState();
}

class _ProbeViewState extends State<_ProbeView> {
  VideoPlayerController? _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  Future<void> _run() async {
    _log('url: $_url');

    try {
      final controller = VideoPlayerController.networkUrl(Uri.parse(_url));
      _controller = controller;
      await controller.initialize();
      final value = controller.value;
      _log(
        'initialize ok: ${value.size.width.toInt()}×${value.size.height.toInt()} '
        'dur=${value.duration.inMilliseconds}ms',
      );
      await controller.play();
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final after = controller.value;
      _log(
        'position after 1.5s: ${after.position.inMilliseconds}ms '
        'isPlaying=${after.isPlaying}',
      );
      final advanced = after.position.inMilliseconds > 300;
      await controller.pause();
      await controller.dispose();
      _log('RESULT: ${advanced ? 'PASS' : 'FAIL(no progress)'}');
      exit(advanced ? 0 : 1);
    } on Object catch (e, st) {
      _log('EXCEPTION $e');
      _log('$st');
      _log('RESULT: FAIL(exception)');
      exit(1);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const ColoredBox(color: Color(0xFF000000));
    }
    return ColoredBox(
      color: const Color(0xFF000000),
      child: Center(child: VideoPlayer(controller)),
    );
  }
}
