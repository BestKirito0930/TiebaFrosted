import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../data/voice_player.dart';
import 'common.dart';
import 'glyphs.dart';
import 'press_scale.dart';

/// 可点击播放的语音气泡（供帖子楼层语音与私信语音共用）。
///
/// 接入 [VoicePlayerCenter]，同一时刻全局仅播放一条；支持实时进度填充、
/// 播放/暂停切换、错误重试，以及长按复制音频链接。
class VoiceMessageBubble extends StatelessWidget {
  const VoiceMessageBubble({
    super.key,
    required this.url,
    required this.durationMs,
    this.center,
    this.compact = false,
    this.foregroundColor,
    this.backgroundColor,
  });

  final String url;
  final int durationMs;
  final VoicePlayerCenter? center;
  final bool compact;
  final Color? foregroundColor;
  final Color? backgroundColor;

  String _formatDuration(Duration d) {
    final totalSec = d.inMilliseconds <= 0 ? 0 : (d.inMilliseconds / 1000).ceil();
    if (totalSec < 60) return '$totalSec″';
    final min = totalSec ~/ 60;
    final sec = totalSec % 60;
    return "$min′${sec.toString().padLeft(2, '0')}″";
  }

  @override
  Widget build(BuildContext context) {
    final player = center ?? VoicePlayerCenter.instance;
    final scheme = context.colorScheme;
    final fg = foregroundColor ?? scheme.primary;
    final bg =
        backgroundColor ?? context.surfaceLevel.next.colorOf(scheme);
    final radius = context.corner(AppCorner.md);

    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final state = player.stateFor(url);
        final pos = player.positionFor(url);
        final dur = player.durationFor(url, fallbackDurationMs: durationMs);
        final ratio = dur.inMilliseconds > 0
            ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
            : 0.0;
        final isActive =
            state == VoicePlayState.playing || state == VoicePlayState.paused;
        final label = switch (state) {
          VoicePlayState.loading => '加载中…',
          VoicePlayState.error => '播放失败 · 点此重试',
          VoicePlayState.playing || VoicePlayState.paused =>
            '${_formatDuration(pos)} / ${_formatDuration(dur)}',
          VoicePlayState.idle =>
            dur > Duration.zero ? '语音 ${_formatDuration(dur)}' : '语音消息',
        };
        final width = compact
            ? (130.0 + (dur.inSeconds.clamp(0, 45) * 1.4))
            : (156.0 + (dur.inSeconds.clamp(0, 60) * 1.6));

        return PressScale(
          scale: 0.97,
          child: GestureDetector(
            onTap: url.isEmpty
                ? null
                : () {
                    Haptics.selectionClick();
                    unawaited(
                      player.toggle(url, fallbackDurationMs: durationMs),
                    );
                  },
            onLongPress: url.isEmpty
                ? null
                : () async {
                    Haptics.mediumImpact();
                    await Clipboard.setData(ClipboardData(text: url));
                    if (context.mounted) showFrostedToast(context, '已复制语音链接');
                  },
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(radius),
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: 118, maxWidth: width),
                child: Stack(
                  children: [
                    Positioned.fill(child: ColoredBox(color: bg)),
                    if (isActive && ratio > 0)
                      Positioned.fill(
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: ratio,
                          child: ColoredBox(
                            color: fg.withValues(alpha: 0.16),
                          ),
                        ),
                      ),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 10 : 12,
                        vertical: compact ? 6 : 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (state == VoicePlayState.loading)
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: ActivityIndicator(size: 14, color: fg),
                            )
                          else
                            GlyphIcon(
                              state == VoicePlayState.playing
                                  ? FrostedGlyphs.pause
                                  : FrostedGlyphs.play,
                              size: 16,
                              color: state == VoicePlayState.error
                                  ? scheme.error
                                  : fg,
                            ),
                          const SizedBox(width: 6),
                          GlyphIcon(
                            FrostedGlyphs.voice,
                            size: 14,
                            color: fg.withValues(alpha: 0.78),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.footnote
                                  .of(context)
                                  .toTabular
                                  .copyWith(
                                    color: state == VoicePlayState.error
                                        ? scheme.error
                                        : fg,
                                    fontWeight: FontWeight.w500,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
