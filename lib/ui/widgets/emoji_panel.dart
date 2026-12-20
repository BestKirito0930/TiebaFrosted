import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/emoticons.dart';
import '../../data/settings.dart';
import 'common.dart';
import 'press_scale.dart';
import 'remote_image.dart';

/// 通用贴吧表情选择面板（回帖半屏面板、全屏发帖页、私信页共用）。
///
/// 顶部按使用频率展示「最近常用」，下方展示经典与扩展贴吧表情，列数随面板宽度自适应。
class TiebaEmojiPanel extends StatelessWidget {
  const TiebaEmojiPanel({
    super.key,
    required this.onSelect,
    required this.height,
    this.backgroundColor,
    this.bottomPadding = 0,
  });

  final ValueChanged<TiebaEmoticon> onSelect;
  final double height;
  final Color? backgroundColor;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    FrostedSettings? settings;
    try {
      settings = context.watch<FrostedSettings>();
    } on Object {
      settings = null;
    }

    final recentNames = settings?.recentEmoticons ?? const <String>[];
    final recents = <TiebaEmoticon>[
      for (final name in recentNames) ?TiebaEmoticons.byName(name),
    ];

    void handleTap(TiebaEmoticon emo) {
      if (settings != null) {
        unawaited(settings.recordRecentEmoticon(emo.name));
      }
      onSelect(emo);
    }

    return Container(
      height: height + bottomPadding,
      color: backgroundColor ?? SurfaceLevel.card.colorOf(scheme),
      padding: EdgeInsets.fromLTRB(12, 8, 12, bottomPadding + 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = gridColumnsFor(
            constraints.maxWidth,
            minTile: 44,
            max: 10,
          );
          return CustomScrollView(
            slivers: [
              if (recents.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '最近常用',
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
                SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                  ),
                  itemCount: recents.length,
                  itemBuilder: (context, idx) => _EmojiTile(
                    emo: recents[idx],
                    onTap: () => handleTap(recents[idx]),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 6),
                    child: Text(
                      '全部表情',
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
              ],
              SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                ),
                itemCount: TiebaEmoticons.all.length,
                itemBuilder: (context, idx) => _EmojiTile(
                  emo: TiebaEmoticons.all[idx],
                  onTap: () => handleTap(TiebaEmoticons.all[idx]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _EmojiTile extends StatelessWidget {
  const _EmojiTile({required this.emo, required this.onTap});

  final TiebaEmoticon emo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: emo.name,
      child: PressScale(
        scale: 0.88,
        child: FrostedTapSurface(
          onPressed: onTap,
          radius: context.corner(AppCorner.sm),
          child: Center(
            child: RemoteImage(
              url: emo.imageUrl,
              width: 28,
              height: 28,
              cacheWidth: 160,
              fit: BoxFit.contain,
              transparentPlaceholder: true,
              fadeIn: false,
            ),
          ),
        ),
      ),
    );
  }
}
