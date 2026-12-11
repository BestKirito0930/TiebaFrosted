import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/html_text.dart';
import '../../data/models.dart';
import '../../data/settings.dart';
import 'post_tile.dart';
import 'preview_sample.dart';

/// 设置里「评论区样式」的实时预览：用**真实的** [PostTile] 渲染一层示例楼，
/// 点上面的「卡片 / 融合」立刻换版式，看到的就是帖子里会得到的那个样子。
///
/// 示例文案来自 [PreviewSample]——和「字体与字号」页的排版预览是同一句话，
/// 所以这里既能看到样式差异，也能顺带看出字号/字重微调的效果。
class CommentStylePreview extends StatelessWidget {
  const CommentStylePreview({super.key, required this.style});

  final CommentStyle style;

  /// 示例楼层。没有任何回调：点正文、长按、点赞都不会触发真实动作。
  static final TiebaPost post = TiebaPost(
    id: -1,
    floor: PreviewSample.floor,
    time: PreviewSample.timestampAt.millisecondsSinceEpoch ~/ 1000,
    authorId: 1,
    author: const TiebaUser(
      id: 1,
      name: PreviewSample.replyUserName,
      nameShow: PreviewSample.replyAuthor,
      ipAddress: PreviewSample.ipRegion,
      levelId: 12,
    ),
    content: const [RichTextNode(PreviewSample.reply)],
    subPostNumber: 2,
    subPosts: [
      TiebaSubPost(
        id: -2,
        time: _time,
        authorId: 2,
        author: const TiebaUser(
          id: 2,
          name: PreviewSample.subUserName,
          nameShow: PreviewSample.subName,
        ),
        content: const [RichTextNode(PreviewSample.subText)],
      ),
      TiebaSubPost(
        id: -3,
        time: _time,
        authorId: 1,
        author: const TiebaUser(
          id: 1,
          name: PreviewSample.subUserName2,
          nameShow: PreviewSample.subName2,
        ),
        content: const [RichTextNode(PreviewSample.subText2)],
      ),
    ],
    agree: const TiebaAgree(agreeNum: PreviewSample.agreeCount),
  );

  static int get _time =>
      PreviewSample.timestampAt.millisecondsSinceEpoch ~/ 1000;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    // 预览画在**页面底色**上：融合样式本来就是铺在页面上的，套在卡片里就看不出
    // 它和卡片的区别了。外面再描一圈细线，免得整块面板和设置卡片糊成一片。
    return SurfaceScope(
      level: SurfaceLevel.page,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: SurfaceLevel.page.colorOf(scheme),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(context.corner(AppCorner.lg)),
            side: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.5),
              width: 0.5,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: PostTile(
            post: post,
            commentStyle: style,
            // 回复按钮给个空动作：预览里也要露出它，否则两种样式看起来都「没有回复入口」。
            onReplyTap: () {},
          ),
        ),
      ),
    );
  }
}
