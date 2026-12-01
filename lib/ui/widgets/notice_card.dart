import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../data/models.dart';
import '../theme.dart';
import 'common.dart';
import 'remote_image.dart';

/// 消息页与通知中心共用的一条通知卡片：谁 + 做了什么 + 内容 + 被回复的帖子。
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.item,
    this.action = '',
    this.unread = false,
    this.onTap,
  });

  final NotificationItem item;

  /// 「回复了你的帖子」「在帖子里 @了你」；消息页按分栏浏览时可以留空。
  final String action;

  /// 通知中心里没看过的那几条，名字后面点一颗小圆点。
  final bool unread;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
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
                        Flexible(
                          child: Text(
                            item.userName.isNotEmpty ? item.userName : '贴吧用户',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.subheadline
                                .of(context)
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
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
                    Text(
                      joinMeta([
                        action,
                        if (item.forumName.isNotEmpty) '${item.forumName}吧',
                        if (item.time > 0) formatTiebaTime(item.time),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (item.content.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              item.content,
              style: AppTextStyle.body.of(context).copyWith(
                color: scheme.onSurface,
              ),
            ),
          ],
          if (item.quoteContent.isNotEmpty || item.title.isNotEmpty) ...[
            const SizedBox(height: 8),
            Builder(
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
                    item.quoteContent.isNotEmpty
                        ? item.quoteContent
                        : item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.footnote
                        .of(innerContext)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
