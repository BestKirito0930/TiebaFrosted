import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../widgets/comment_style_preview.dart';
import '../widgets/common.dart';
import '../widgets/segmented_capsule.dart';

/// 评论区样式：卡片 / 融合、楼层间距与留白，上面带一层示例楼的实时预览。
///
/// 原来挤在「自定义显示」里，调一下要先跳两级；现在位于一级设置的「内容与体验」，
/// 进来就能看到预览、直接拖松紧。
class SettingsCommentPage extends StatelessWidget {
  const SettingsCommentPage({super.key});

  static String styleSubtitle(CommentStyle style) =>
      style == CommentStyle.merged
      ? '主楼仍是一张卡片；回复区铺在页面底色上，头像、昵称、正文、时间与发帖所在地一眼看完，楼中楼预览直接展现在楼层下方。'
      : '每条楼层独立成卡片，楼中楼预览、点赞与回复按钮都收在卡片里。';

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final scheme = context.colorScheme;
    final percent = (settings.commentSpacing * 100).round();

    return FrostedPage(
      title: '评论区样式',
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          const FrostedSectionTitle('预览'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: CommentStylePreview(style: settings.commentStyle),
          ),
          const FrostedSectionTitle('样式'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FrostedCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FrostedSegmentedControl<CommentStyle>(
                    value: settings.commentStyle,
                    onChanged: settings.setCommentStyle,
                    segments: const [
                      (CommentStyle.card, '卡片'),
                      (CommentStyle.merged, '融合'),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    styleSubtitle(settings.commentStyle),
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          const FrostedSectionTitle('楼层间距与留白'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FrostedCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '松紧',
                        style: AppTextStyle.subheadline.of(context),
                      ),
                      const Spacer(),
                      if (percent != 100) ...[
                        FrostedTapSurface(
                          onPressed: () {
                            Haptics.selectionClick();
                            settings.setCommentSpacing(1);
                          },
                          pill: true,
                          fill: scheme.primary.withValues(alpha: 0.12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            child: Text(
                              '重置 100%',
                              style: AppTextStyle.caption2.of(context).copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        '$percent%',
                        style: AppTextStyle.footnote.of(context).copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Slider(
                    value: settings.commentSpacing.clamp(
                      minCommentSpacing,
                      maxCommentSpacing,
                    ),
                    min: minCommentSpacing,
                    max: maxCommentSpacing,
                    divisions: 18,
                    label: '$percent%',
                    onChanged: settings.setCommentSpacing,
                  ),
                  Text(
                    '100% 就是默认这套：卡片每层 8dp、融合 14dp 的楼间距，楼内上下各 8dp。'
                    '往小拖更紧凑（一屏多看一层），往大拖更透气。',
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
