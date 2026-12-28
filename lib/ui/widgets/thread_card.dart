import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/html_text.dart';
import '../../data/font_scale.dart';
import '../../data/models.dart';
import '../../data/settings.dart';
import '../../data/store.dart';
import '../font_tuning.dart';
import '../routes.dart';
import '../theme.dart';
import 'author_remark.dart';
import 'common.dart';
import 'glyphs.dart';
import 'inline_video.dart';
import 'origin_thread_card.dart';
import 'press_scale.dart';
import 'remote_image.dart';
import 'rich_text.dart';

/// 贴吧帖子卡片（支持按压缩放 L1、点赞动效 L2、计数滚动 L3、长按菜单与无障碍语义）。
class ThreadCard extends StatelessWidget {
  const ThreadCard({
    super.key,
    required this.thread,
    this.showForumBadge = true,
    this.compact = false,
    this.onTap,
    this.onLongPress,
    this.onForumTap,
    this.onAuthorTap,
    this.onAgreeTap,
    this.onCommentTap,
    this.onImageTap,
  });

  final TiebaThread thread;
  final bool showForumBadge;

  /// 单行精简：只留角标与标题，不画作者、摘要、图片和操作栏。
  /// 吧页的置顶帖（公告、吧规一类）用它，避免置顶内容占掉半屏。
  final bool compact;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onForumTap;
  final VoidCallback? onAuthorTap;
  final VoidCallback? onAgreeTap;

  /// 点评论按钮：直接进帖子并定位到回复区；为空时退回 [onTap]。
  final VoidCallback? onCommentTap;
  final void Function(List<RichImageNode> images, int index)? onImageTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final title = thread.displayTitle;

    if (compact) {
      return Semantics(
        button: true,
        label: '${thread.isTop ? "置顶 " : ""}$title',
        child: FrostedCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          onPressed: onTap,
          onLongPress: onLongPress == null
              ? null
              : () {
                  Haptics.mediumImpact();
                  onLongPress!();
                },
          child: Row(
            children: [
              if (thread.isTop) ...[
                FrostedTag(label: '置顶', color: scheme.error),
                const SizedBox(width: 8),
              ],
              if (thread.isGood) ...[
                FrostedTag(label: '精', color: context.warning),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  title.isNotEmpty ? title : '（无标题）',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context
                      .tuneText(AppTextStyle.subheadline, FontCategory.title)
                      .copyWith(color: scheme.onSurface),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final (
      :showThreadAbstract,
      :showBothUsernameAndNickname,
      :showSingleLineTitle,
      :hideMedia,
      :hideIpAddress,
      :dimReadThreads,
      :feedImageSize,
      :forumFirstOnHeader,
    ) = context
        .select<
          FrostedSettings,
          ({
            bool showThreadAbstract,
            bool showBothUsernameAndNickname,
            bool showSingleLineTitle,
            bool hideMedia,
            bool hideIpAddress,
            bool dimReadThreads,
            FeedImageSize feedImageSize,
            bool forumFirstOnHeader,
          })
        >(
          (s) => (
            showThreadAbstract: s.showThreadAbstract,
            showBothUsernameAndNickname: s.showBothUsernameAndNickname,
            showSingleLineTitle: s.showSingleLineTitle,
            hideMedia: s.hideMedia,
            hideIpAddress: s.hideIpAddress,
            dimReadThreads: s.dimReadThreads,
            feedImageSize: s.feedImageSize,
            forumFirstOnHeader: s.cardHeaderForumFirst,
          ),
        );
    final isRead =
        dimReadThreads && _isThreadReadOf(context, thread.effectiveId);
    final titleColor = isRead ? scheme.onSurfaceVariant : scheme.onSurface;
    // 头部两种排法：默认「左上头像 + 昵称 + 时间，右上吧名胶囊」，开关打开后
    // 换成「左上吧名 + 时间，右上用户名胶囊」。两种排法里，左边那块永远进左边
    // 那个名字的页面，右上胶囊永远进胶囊里那个名字的页面。
    //
    // 吧页（[showForumBadge] 为 false）不跟着翻：那一页里吧名本来就不必再写一遍。
    final forumFirst =
        forumFirstOnHeader && showForumBadge && thread.forumName.isNotEmpty;
    final abstractText = thread.abstractText.trim();
    final tabName = thread.tabName.trim();
    final showAbs =
        showThreadAbstract && abstractText.isNotEmpty && abstractText != title;
    final metaParts = <String>[
      // 昵称占标题行，用户名以 @ 形式排在时间前面。吧名占位时昵称搬去了右上
      // 胶囊，这一行只剩时间与发帖地。
      if (showBothUsernameAndNickname && !forumFirst) thread.author.atUserName,
      if (thread.createTime > 0)
        formatTiebaTime(thread.createTime)
      else if (thread.lastTimeInt > 0)
        formatTiebaTime(thread.lastTimeInt)
      else if (thread.lastTimeStr.isNotEmpty)
        thread.lastTimeStr,
      if (!hideIpAddress && thread.author.ipAddress.isNotEmpty)
        thread.author.ipAddress,
    ];
    final metaLine = joinMeta(metaParts);
    // 设过备注就按备注叫：卡片头、右上胶囊都跟着换，避免同一张卡出现两个名字。
    final authorName = remarkNameOf(
      context,
      thread.author.id,
      thread.author.displayName,
    );

    return Semantics(
      button: true,
      label:
          '${thread.forumName.isNotEmpty ? "${thread.forumName}吧 " : ""}$title',
      child: FrostedCard(
        onPressed: onTap,
        onLongPress: onLongPress == null
            ? null
            : () {
                Haptics.mediumImpact();
                onLongPress!();
              },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: forumFirst ? onForumTap : onAuthorTap,
                  child: forumFirst
                      ? _CardTitleMark(
                          label: thread.forumName,
                          avatarUrl: thread.forumAvatar,
                          size: 32,
                        )
                      : Avatar(url: thread.author.portrait, size: 32),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: forumFirst ? onForumTap : onAuthorTap,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                forumFirst
                                    ? '${thread.forumName}吧'
                                    : authorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context
                                    .tuneText(
                                      AppTextStyle.subheadline,
                                      forumFirst
                                          ? FontCategory.title
                                          : FontCategory.author,
                                      emphasized: forumFirst,
                                    )
                                    .copyWith(color: scheme.onSurface),
                              ),
                            ),
                            if (!forumFirst &&
                                authorName != thread.author.displayName) ...[
                              const SizedBox(width: 4),
                              AuthorRemarkMark(color: scheme.onSurfaceVariant),
                            ],
                            if (!forumFirst && thread.author.levelId > 0) ...[
                              const SizedBox(width: 6),
                              FrostedTag(label: 'Lv.${thread.author.levelId}'),
                            ],
                          ],
                        ),
                        if (metaLine.isNotEmpty)
                          Text(
                            metaLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.caption1
                                .of(context)
                                .copyWith(color: scheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ),
                if (forumFirst) ...[
                  const SizedBox(width: 8),
                  _HeaderCapsule(
                    key: const ValueKey('thread-card-user-pill'),
                    onPressed: onAuthorTap,
                    avatarUrl: thread.author.portrait,
                    label: authorName,
                    serviceTag: thread.author.levelId > 0
                        ? 'Lv.${thread.author.levelId}'
                        : null,
                    // 昵称搬进胶囊之后，「同时显示用户名与昵称」把 @ID 也带在这里，
                    // 免得开了开关反而看不到用户名。
                    detail: showBothUsernameAndNickname
                        ? thread.author.atUserName
                        : null,
                  ),
                ] else if (showForumBadge && thread.forumName.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  _HeaderCapsule(
                    key: const ValueKey('thread-card-forum-pill'),
                    onPressed: onForumTap,
                    label: '${thread.forumName}吧',
                    emphasized: true,
                  ),
                ] else if (!showForumBadge && tabName.isNotEmpty) ...[
                  // 吧页里不再重复吧名，右上胶囊改摆帖子所属分区。
                  const SizedBox(width: 8),
                  _HeaderCapsule(
                    key: const ValueKey('thread-card-tab-pill'),
                    label: tabName,
                    emphasized: true,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (thread.isTop) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 3, right: 6),
                    child: FrostedTag(label: '置顶', color: scheme.error),
                  ),
                ],
                if (thread.isGood) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 3, right: 6),
                    child: FrostedTag(label: '精', color: context.warning),
                  ),
                ],
                if (thread.isShare) ...[
                  const Padding(
                    padding: EdgeInsets.only(top: 3, right: 6),
                    child: FrostedTag(label: '转发'),
                  ),
                ],
                Expanded(
                  child: Text(
                    title.isNotEmpty ? title : '（无标题）',
                    maxLines: showSingleLineTitle ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: context
                        .tuneText(AppTextStyle.headline, FontCategory.title)
                        .copyWith(color: titleColor),
                  ),
                ),
              ],
            ),
            if (showAbs) ...[
              const SizedBox(height: 6),
              Text(
                abstractText,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: context
                    .tuneText(AppTextStyle.subheadline, FontCategory.body)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
            if (thread.isShare &&
                (thread.originThread?.hasAnyInfo ?? false)) ...[
              const SizedBox(height: 10),
              OriginThreadCard(
                origin: thread.originThread!,
                hideMedia: hideMedia,
                compact: true,
                onTap: thread.originThread!.effectiveThreadId > 0
                    ? () => openThread(
                        context,
                        threadId: thread.originThread!.effectiveThreadId,
                        forumId: thread.originThread!.forumId,
                        forumName: thread.originThread!.forumName,
                        initialTitle: thread.originThread!.displayTitle,
                      )
                    : null,
                onImageTap: onImageTap,
              ),
            ] else if (!hideMedia && thread.video != null) ...[
              const SizedBox(height: 10),
              // 16:9 的预览别跟着宽内容列一路放大，并跟随信息流预览图大小档位。
              // 视频在卡片内直接内联播放：静音自动播，离屏暂停并释放，点画面切播放/暂停。
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: switch (feedImageSize) {
                    FeedImageSize.compact => mediaMaxWidth * 0.68,
                    FeedImageSize.standard => mediaMaxWidth,
                    FeedImageSize.large => mediaMaxWidth,
                  },
                ),
                child: InlineVideo(
                  key: ValueKey('inline-video-${thread.effectiveId}'),
                  url: thread.video!.videoUrl,
                  thumbnailUrl: thread.video!.thumbnailUrl,
                  aspectRatio: feedImageSize == FeedImageSize.large
                      ? 16 / 10
                      : 16 / 9,
                  durationSeconds: thread.video!.duration,
                  onOpenDetail: onTap,
                ),
              ),
            ] else if (!hideMedia && thread.images.isNotEmpty) ...[
              const SizedBox(height: 10),
              TiebaImageGrid(
                images: thread.images,
                maxDisplay: 3,
                imageSize: feedImageSize,
                onTap: onImageTap == null
                    ? null
                    : (idx) => onImageTap!(thread.images, idx),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                _ActionPill(
                  tooltip: thread.agree.isAgreed ? '取消点赞' : '点赞',
                  active: thread.agree.isAgreed,
                  activeColor: scheme.error,
                  glyph: FrostedGlyphs.thumbUp,
                  animated: true,
                  label: thread.agree.displayCount > 0
                      ? formatCount(thread.agree.displayCount)
                      : '赞',
                  onTap: onAgreeTap,
                ),
                const SizedBox(width: 14),
                _ActionPill(
                  tooltip: '查看评论',
                  glyph: FrostedGlyphs.comment,
                  label: thread.replyNum > 0
                      ? formatCount(thread.replyNum)
                      : '回复',
                  onTap: onCommentTap ?? onTap,
                ),
                if (thread.viewNum > 0) ...[
                  const Spacer(),
                  Text(
                    '${formatCount(thread.viewNum)} 浏览',
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

bool _isThreadReadOf(BuildContext context, int threadId) {
  if (threadId <= 0) return false;
  try {
    return context.select<FrostedStore, bool>(
      (store) => store.isThreadRead(threadId),
    );
  } on ProviderNotFoundException {
    return false;
  }
}

/// 卡片左上那颗圆形标记：能拿到吧头像就画头像，拿不到就用吧名首字兜底。
///
/// 这一侧代表的是「吧」而不是「人」，所以不用 [Avatar] 的那个人形占位图，
/// 否则一排「吧名 + 人形图标」看着像在说这是某个人发的。
class _CardTitleMark extends StatelessWidget {
  const _CardTitleMark({
    required this.label,
    required this.avatarUrl,
    this.size = 32,
  });

  final String label;
  final String avatarUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (avatarUrl.trim().isNotEmpty) return Avatar(url: avatarUrl, size: size);
    final scheme = context.colorScheme;
    final initial = label.isEmpty
        ? '吧'
        : String.fromCharCode(label.runes.first);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: scheme.primary.withValues(alpha: 0.14),
        shape: AppShape.full,
      ),
      child: Text(
        initial,
        maxLines: 1,
        style: AppTextStyle.subheadline
            .of(context, emphasized: true)
            .copyWith(color: scheme.primary),
      ),
    );
  }
}

/// 卡片右上那颗胶囊：装吧名，或者装用户名。
///
/// 两种排法共用同一副外观（比卡片亮一层的胶囊底 + 粗体名字），只换里面是谁；
/// 名字过长时整颗胶囊收在 [maxWidth] 以内并省略，不把左边那块挤没。
class _HeaderCapsule extends StatelessWidget {
  const _HeaderCapsule({
    super.key,
    required this.label,
    this.onPressed,
    this.avatarUrl,
    this.detail,
    this.serviceTag,
    this.emphasized = false,
  });

  final String label;
  final VoidCallback? onPressed;

  /// 给了头像就画在名字前面（用户名胶囊用作者头像）。
  final String? avatarUrl;

  /// 名字后面的浅色补充，例如「同时显示用户名与昵称」打开时的 `@用户名`。
  final String? detail;

  /// 名字后面的一颗小徽章，例如 `Lv.6`。
  final String? serviceTag;

  /// 吧名胶囊用主题色，用户名胶囊用正文色：一眼分得清哪颗进吧、哪颗进主页。
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final color = emphasized ? scheme.primary : scheme.onSurface;
    final leading = avatarUrl == null
        ? null
        : Avatar(url: avatarUrl!, size: 18);
    final detailText = detail;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 190),
      child: FrostedTapSurface(
        onPressed: onPressed,
        pill: true,
        // 卡片本身已经是 next 层级，用同色填充等于看不见；
        // 这里给它一层更亮的胶囊底，明确是颗按钮。
        fill: scheme.surfaceContainerHigh,
        child: Padding(
          padding: EdgeInsets.fromLTRB(leading == null ? 10 : 5, 4, 10, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[leading, const SizedBox(width: 6)],
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: label),
                      if (detailText != null && detailText.isNotEmpty)
                        TextSpan(
                          text: ' $detailText',
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: color, fontWeight: FontWeight.w600),
                ),
              ),
              if (serviceTag != null) ...[
                const SizedBox(width: 5),
                FrostedTag(label: serviceTag!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.tooltip,
    required this.glyph,
    required this.label,
    this.active = false,
    this.activeColor,
    this.animated = false,
    this.onTap,
  });

  final String tooltip;
  final Glyph glyph;
  final String label;
  final bool active;
  final Color? activeColor;
  final bool animated;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final color = active
        ? (activeColor ?? scheme.primary)
        : scheme.onSurfaceVariant;
    final iconWidget = animated && !context.disableAnimations
        ? IconTheme(
            data: IconThemeData(size: 16, color: color),
            child: AnimatedGlyph(glyph: glyph, filled: active),
          )
        : GlyphIcon(glyph, size: 16, color: color, fill: active ? 1 : 0);

    return Semantics(
      button: onTap != null,
      label: '$tooltip $label',
      child: PressScale(
        scale: 0.94,
        enabled: onTap != null,
        child: FrostedTapSurface(
          onPressed: onTap == null
              ? null
              : () {
                  Haptics.lightImpact();
                  onTap!();
                },
          pill: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 34, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  iconWidget,
                  const SizedBox(width: 5),
                  if (animated)
                    CountRoll(
                      text: label,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(
                            color: color,
                            fontWeight: active
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                    )
                  else
                    Text(
                      label,
                      maxLines: 1,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(
                            color: color,
                            fontWeight: active
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
