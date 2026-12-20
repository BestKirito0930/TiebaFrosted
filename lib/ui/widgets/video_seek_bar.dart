import 'package:flutter/widgets.dart';

/// 视频进度条：整宽轨道 + 白色圆点，32dp 命中高度，并显式声明横向拖动，
/// 避免在手势竞技场中被卡片路由的侧滑返回抢走。
class VideoSeekBar extends StatefulWidget {
  const VideoSeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    required this.onScrubChanged,
    this.trackHeight = 4,
    this.height = 32,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<bool> onScrubChanged;
  final double trackHeight;
  final double height;

  @override
  State<VideoSeekBar> createState() => _VideoSeekBarState();
}

class _VideoSeekBarState extends State<VideoSeekBar> {
  double? _scrubRatio;

  double _ratioAt(double dx, double width) {
    if (width <= 0) return 0;
    return (dx / width).clamp(0.0, 1.0).toDouble();
  }

  Duration _target(double ratio) {
    final total = widget.duration.inMilliseconds;
    return Duration(milliseconds: (total * ratio).round());
  }

  void _start(double dx, double width) {
    if (widget.duration <= Duration.zero) return;
    final ratio = _ratioAt(dx, width);
    setState(() => _scrubRatio = ratio);
    widget.onScrubChanged(true);
    widget.onSeek(_target(ratio));
  }

  void _update(double dx, double width) {
    if (_scrubRatio == null) return;
    final ratio = _ratioAt(dx, width);
    setState(() => _scrubRatio = ratio);
    widget.onSeek(_target(ratio));
  }

  void _end() {
    if (_scrubRatio == null) return;
    widget.onSeek(_target(_scrubRatio!));
    if (mounted) setState(() => _scrubRatio = null);
    widget.onScrubChanged(false);
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.duration.inMilliseconds;
    final ratio =
        _scrubRatio ??
        (total <= 0
            ? 0.0
            : (widget.position.inMilliseconds / total)
                  .clamp(0.0, 1.0)
                  .toDouble());
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final track = widget.trackHeight;
        final trackTop = (widget.height - track) / 2;
        final thumb = _scrubRatio == null ? 10.0 : 14.0;
        final fill = (width * ratio).clamp(0.0, width).toDouble();
        final thumbLeft = (fill - thumb / 2)
            .clamp(0.0, (width - thumb).clamp(0.0, width))
            .toDouble();
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (d) => _start(d.localPosition.dx, width),
          onHorizontalDragUpdate: (d) => _update(d.localPosition.dx, width),
          onHorizontalDragEnd: (_) => _end(),
          onHorizontalDragCancel: _end,
          onTapDown: (d) => _start(d.localPosition.dx, width),
          onTapUp: (_) => _end(),
          child: SizedBox(
            height: widget.height,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: trackTop,
                  height: track,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0x4DFFFFFF),
                      borderRadius: BorderRadius.circular(track / 2),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: trackTop,
                  height: track,
                  width: fill,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(track / 2),
                    ),
                  ),
                ),
                Positioned(
                  left: thumbLeft,
                  top: (widget.height - thumb) / 2,
                  width: thumb,
                  height: thumb,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color(0xFFFFFFFF),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
