import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../data/models.dart';
import '../../data/notice_center.dart';
import '../theme.dart';
import 'common.dart';
import 'glyphs.dart';
import 'remote_image.dart';

/// 消息页与通知中心共用的一条通知卡片：谁 + 做了什么 + 内容 + 被回复的帖子。
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.item,
    this.action = '',
    this.kind,
    this.unread = false,
    this.onTap,
    this.pending = false,
  });

  final NotificationItem item;

  /// 「回复了你的帖子」「赞了你的帖子」「在帖子里 @了你」；消息页按分栏浏览时
  /// 可以留空。
  final String action;

  /// 通知类型：只影响动作行前面那颗小图标，留空就只显示文字。
  final NoticeKind? kind;

  /// 通知中心里没看过的那几条，名字后面点一颗小圆点。
  final bool unread;

  final VoidCallback? onTap;

  /// 还在补资料：缺的字段画骨架条，而不是先留空再突然填上。
  ///
  /// 只有 [kind] 为点赞时会用到——回复 / @提到 的名字与正文本来就在响应里。
  final bool pending;

  static Glyph? _glyphOf(NoticeKind? kind) => switch (kind) {
    NoticeKind.reply => FrostedGlyphs.comment,
    NoticeKind.like => FrostedGlyphs.thumbUp,
    NoticeKind.at => FrostedGlyphs.at,
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final glyph = _glyphOf(kind);
    final metaStyle = AppTextStyle.caption1
        .of(context)
        .copyWith(color: scheme.onSurfaceVariant);
    // 点赞卡片没有「对方说了什么」，重点是「赞了你哪条帖子」，所以走详情块；
    // 回复 / @提到 的正文才是重点，仍按正文 + 引用块渲染。
    // 正在补资料时也走详情块——这时要显示骨架而不是留空。
    final showLikedBlock =
        kind == NoticeKind.like && (pending || _hasLikedContent);

    return FrostedCard(
      onPressed: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Avatar(url: item.userPortrait, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (pending && item.userName.isEmpty)
                          // 名字还在补：给一条等宽骨架，别先亮出「贴吧用户」
                          // 再跳成真名。
                          const Flexible(
                            child: SizedBox(
                              width: 88,
                              child: SkeletonPill(width: 88, height: 12),
                            ),
                          )
                        else
                          Flexible(
                            child: Text(
                              item.userName.isNotEmpty
                                  ? item.userName
                                  : '贴吧用户',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.subheadline
                                  .of(context)
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        if (kind == NoticeKind.like) ...[
                          const SizedBox(width: 6),
                          GlyphIcon(
                            FrostedGlyphs.thumbUp,
                            size: 13,
                            color: scheme.primary,
                          ),
                        ],
                        if (unread) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: ShapeDecoration(
                              color: scheme.primary,
                              shape: AppShape.full,
                            ),
                          ),
                        ],
                      ],
                    ),
                    Row(
                      children: [
                        if (glyph != null) ...[
                          GlyphIcon(glyph, size: 12, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            joinMeta([
                              action,
                              if (item.forumName.isNotEmpty) '${item.forumName}吧',
                              if (item.time > 0) formatTiebaTime(item.time),
                            ]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: metaStyle,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (showLikedBlock) _likedBlock(context, scheme, pending),
          if (!showLikedBlock && item.content.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              item.content,
              style: AppTextStyle.body.of(context).copyWith(
                color: scheme.onSurface,
              ),
            ),
          ],
          if (!showLikedBlock &&
              (item.quoteContent.isNotEmpty || item.title.isNotEmpty)) ...[
            const SizedBox(height: 8),
            _quotedBlock(context, scheme),
          ],
        ],
      ),
    );
  }

  bool get _hasLikedContent =>
      item.title.isNotEmpty ||
      item.quoteContent.isNotEmpty ||
      item.content.isNotEmpty;

  /// 被点赞的内容详情：吧名小标签 + 标题 + 摘要，整块可点进原帖。
  ///
  /// [pending] 为真且标题还空着时画两条骨架，避免「先空一块、再突然填上」。
  Widget _likedBlock(BuildContext context, ColorScheme scheme, bool pending) {
    if (pending && item.title.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Builder(
          builder: (innerContext) {
            final blockLevel = innerContext.surfaceLevel.next;
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 11),
              decoration: ShapeDecoration(
                color: blockLevel.colorOf(scheme),
                shape: AppShape.md,
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonPill(width: 64, height: 9),
                  SizedBox(height: 8),
                  SkeletonPill(width: double.infinity, height: 12),
                  SizedBox(height: 6),
                  SkeletonPill(width: 180, height: 10),
                ],
              ),
            );
          },
        ),
      );
    }
    return Builder(
      builder: (innerContext) {
        final blockLevel = innerContext.surfaceLevel.next;
        final title = item.title.isNotEmpty
            ? item.title
            : (item.quoteContent.isNotEmpty ? item.quoteContent : item.content);
        final summary = item.title.isNotEmpty &&
                item.quoteContent.isNotEmpty &&
                item.quoteContent != item.title
            ? item.quoteContent
            : (item.title.isNotEmpty && item.content.isNotEmpty ? item.content : '');
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
            decoration: ShapeDecoration(
              color: blockLevel.colorOf(scheme),
              shape: AppShape.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.forumName.isNotEmpty) ...[
                  Row(
                    children: [
                      GlyphIcon(
                        FrostedGlyphs.forum,
                        size: 12,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '${item.forumName}吧',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption2
                              .of(innerContext)
                              .copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                ],
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(innerContext)
                      .copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                if (summary.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption1
                        .of(innerContext)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
                if (title.isEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '点开查看被赞的内容',
                    style: AppTextStyle.caption1
                        .of(innerContext)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// 回复 / @提到 的引用块：被回复的那条帖子。
  Widget _quotedBlock(BuildContext context, ColorScheme scheme) {
    return Builder(
      builder: (innerContext) {
        final blockLevel = innerContext.surfaceLevel.next;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: ShapeDecoration(
            color: blockLevel.colorOf(scheme),
            shape: AppShape.md,
          ),
          child: Text(
            item.quoteContent.isNotEmpty ? item.quoteContent : item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.footnote
                .of(innerContext)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        );
      },
    );
  }
}
