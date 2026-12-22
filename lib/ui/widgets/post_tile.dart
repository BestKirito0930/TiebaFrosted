import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/emoticons.dart';
import '../../core/html_text.dart';
import '../../data/font_scale.dart';
import '../../data/models.dart';
import '../../data/settings.dart';
import '../font_tuning.dart';
import '../theme.dart';
import 'author_remark.dart';
import 'common.dart';
import 'glyphs.dart';
import 'press_scale.dart';
import 'remote_image.dart';
import 'rich_text.dart';

/// 评论区纵向节奏的基准值，设置里的「行距与留白」（[FrostedSettings.commentSpacing]）
/// 按比例缩放这一整套：1.0 就是默认的这套数值。
///
/// 卡片 12dp 内边距 / 楼间距 8dp，融合楼间距 14dp，楼内上下留白 8dp。
const double floorCardInset = 12;
const double floorHeaderGap = 8;
const double floorBodyGap = 8;

/// 楼与楼之间的间隙：卡片一张张卡面，缝隙窄；融合靠留白分层，松一点。
double floorGapFor(CommentStyle style, [double spacing = 1.0]) =>
    (style == CommentStyle.merged ? 14 : 8) * spacing;

/// 卡片内边距：水平固定，竖直跟着松紧走。
EdgeInsets floorCardPaddingFor(double spacing) =>
    EdgeInsets.symmetric(horizontal: floorCardInset, vertical: floorCardInset * spacing);

/// 融合样式的楼层自身上下留白。
EdgeInsets floorMergedPaddingFor(double spacing) =>
    EdgeInsets.symmetric(vertical: 1 * spacing);

/// 计数位的固定宽度：没有计数时留空、一两位数字正好放下，更长的数字等比缩一点。
///
/// 楼层之间「回复」「赞」对不齐，根源就是这一位：没有计数时按钮窄一截，有计数时
/// 宽一截，右对齐的融合样式于是整体左移 10dp 上下。把这一位钉死以后，两颗按钮的
/// 宽度在每一楼都一样，图标与文字都停在同一列。
const double floorCountSlotWidth = 12;

/// 卡片样式的「赞 / 数字」共用同一个字位，按两字宽留。
const double floorCardCountSlotWidth = 16;

/// 帖子详情页单个楼层组件（支持楼主/吧务标签、富文本、楼中楼预览块、点赞 L2 动效与操作栏）。
///
/// 评论区有「卡片」与「融合」两种排版：卡片给每层一张 FrostedCard，融合把楼层
/// 直接铺在页面上（头像 + 正文 + 时间/发帖地 + 点赞一行到底，楼中楼预览块紧跟下方）。
class PostTile extends StatelessWidget {
  const PostTile({
    super.key,
    required this.post,
    this.lzUserId = 0,
    this.isFirstFloor = false,
    this.replyCount,
    this.leadingTitle = '',
    this.commentStyle,
    this.showUsername,
    this.hideMedia,
    this.spacing,
    this.onAuthorTap,
    this.onAgreeTap,
    this.onReplyTap,
    this.onCopyTap,
    this.onSubPostsTap,
    this.onMoreTap,
    this.onLinkTap,
    this.onAtTap,
    this.onImageTap,
    this.onVideoTap,
  });

  final TiebaPost post;
  final int lzUserId;
  final bool isFirstFloor;

  /// 覆盖回复按钮上的计数。首楼用它显示整贴回复数（主楼本身没有楼中楼）。
  final int? replyCount;

  /// 正文首行的加粗标题；主楼用它承载帖子标题，不再单独占一块。
  final String leadingTitle;

  /// 由列表页整体订阅后下发，避免每条楼层重复向 `FrostedSettings` 注册监听。
  final CommentStyle? commentStyle;
  final bool? showUsername;
  final bool? hideMedia;

  /// 评论区松紧（1.0 = 默认）。为空时从设置里取。
  final double? spacing;
  final VoidCallback? onAuthorTap;
  final VoidCallback? onAgreeTap;
  final VoidCallback? onReplyTap;

  /// 长按正文：直接打开「复制」面板（可长按框选），不用先进菜单。
  final VoidCallback? onCopyTap;
  final VoidCallback? onSubPostsTap;
  final VoidCallback? onMoreTap;
  final void Function(String url)? onLinkTap;
  final void Function(int uid, String name)? onAtTap;
  final void Function(List<RichImageNode> images, int index)? onImageTap;
  final void Function(RichVideoNode video)? onVideoTap;

  bool get _isLz => lzUserId > 0 && post.author.id == lzUserId;

  bool get _isMainPost => isFirstFloor && post.floor <= 1;

  /// 楼中楼总数：接口给的计数优先，缺失时退回已带下来的预览条数。
  int get _subPostTotal =>
      post.subPostNumber > 0 ? post.subPostNumber : post.subPosts.length;

  @override
  Widget build(BuildContext context) {
    final CommentStyle style;
    final bool showUser;
    final bool hideMediaFlag;
    final double spacingFactor;
    if (commentStyle != null && showUsername != null && hideMedia != null) {
      style = commentStyle!;
      showUser = showUsername!;
      hideMediaFlag = hideMedia!;
      spacingFactor = spacing ?? 1.0;
    } else {
      final slice = context
          .select<
            FrostedSettings,
            ({
              CommentStyle commentStyle,
              bool showUsername,
              bool hideMedia,
              double spacing,
            })
          >(
            (s) => (
              commentStyle: s.commentStyle,
              showUsername: s.showBothUsernameAndNickname,
              hideMedia: s.hideMedia,
              spacing: s.commentSpacing,
            ),
          );
      style = commentStyle ?? slice.commentStyle;
      showUser = showUsername ?? slice.showUsername;
      hideMediaFlag = hideMedia ?? slice.hideMedia;
      spacingFactor = spacing ?? slice.spacing;
    }
    // 首楼（主楼）始终是一张卡片：融合样式只改回复区。楼中楼页顶部那块
    // 虽然也带 isFirstFloor，但它是被点开的普通楼层，仍跟随融合排版。
    if (style == CommentStyle.merged && !_isMainPost) {
      return _buildMerged(
        context,
        showUsername: showUser,
        hideMedia: hideMediaFlag,
        spacing: spacingFactor,
      );
    }
    return _buildCard(
      context,
      showUsername: showUser,
      hideMedia: hideMediaFlag,
      spacing: spacingFactor,
    );
  }

  Widget _buildCard(
    BuildContext context, {
    required bool showUsername,
    required bool hideMedia,
    required double spacing,
  }) {
    final scheme = context.colorScheme;
    final authorName = remarkNameOf(
      context,
      post.author.id,
      post.author.displayName,
    );
    // 昵称占标题行，用户名以 @ 形式排在第二行最前；融合样式共用这一份。
    final meta = floorMetaLine(
      userName: showUsername ? post.author.atUserName : '',
      floor: post.floor,
      time: post.time,
      ipAddress: post.author.ipAddress,
    );
    return FrostedCard(
      // 单楼留白比默认的 14 再收 2dp，并跟随设置里的松紧缩放。
      padding: floorCardPaddingFor(spacing),
      onLongPress: onMoreTap == null
          ? null
          : () {
              Haptics.mediumImpact();
              onMoreTap!();
            },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: onAuthorTap,
                child: Avatar(url: post.author.portrait, size: 36),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: onAuthorTap,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              authorName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context
                                  .tuneText(
                                    _isMainPost
                                        ? AppTextStyle.headline
                                        : AppTextStyle.subheadline,
                                    FontCategory.author,
                                    emphasized: !_isMainPost,
                                  )
                                  .copyWith(color: scheme.onSurface),
                            ),
                          ),
                          if (authorName != post.author.displayName) ...[
                            const SizedBox(width: 4),
                            AuthorRemarkMark(color: scheme.onSurfaceVariant),
                          ],
                          if (_isLz) ...[
                            const SizedBox(width: 6),
                            const FrostedTag(label: '楼主'),
                          ],
                          if (post.author.isBawu) ...[
                            const SizedBox(width: 6),
                            FrostedTag(label: '吧务', color: context.warning),
                          ],
                          if (post.author.levelId > 0) ...[
                            const SizedBox(width: 6),
                            FrostedTag(
                              label: 'Lv.${post.author.levelId}',
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ],
                      ),
                      if (meta.isNotEmpty)
                        Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: floorMetaStyle(context),
                        ),
                    ],
                  ),
                ),
              ),
              if (onMoreTap != null)
                IconButton(
                  onPressed: onMoreTap,
                  tooltip: '更多操作',
                  icon: GlyphIcon(
                    FrostedGlyphs.more,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          SizedBox(height: floorHeaderGap * spacing),
          if (leadingTitle.isNotEmpty) ...[
            Text(
              leadingTitle,
              style: context
                  .tuneText(AppTextStyle.body, FontCategory.title)
                  .copyWith(color: scheme.onSurface),
            ),
            SizedBox(height: 6 * spacing),
          ],
          _buildContent(context, hideMedia: hideMedia, scheme: scheme),
          if (!isFirstFloor && _subPostTotal > 0) ...[
            SizedBox(height: floorHeaderGap * spacing),
            // 卡片内层的底色要取卡片这一层的下一级，所以取内层 context。
            Builder(
              builder: (innerContext) => _buildSubPostsBlock(
                innerContext,
                scheme,
                showUsername: showUsername,
              ),
            ),
          ],
          SizedBox(height: floorBodyGap * spacing),
          Row(
            children: [
              _buildCardAgree(context, scheme),
              const SizedBox(width: 12),
              if (onReplyTap != null)
                PressScale(
                  scale: 0.94,
                  child: FrostedTapSurface(
                    onPressed: onReplyTap,
                    pill: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GlyphIcon(
                            FrostedGlyphs.comment,
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            (replyCount ?? post.subPostNumber) > 0
                                ? formatCount(replyCount ?? post.subPostNumber)
                                : '回复',
                            style: AppTextStyle.footnote
                                .of(context)
                                .copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// 融合样式：没有卡片底、没有独立操作栏，楼层像官方客户端一样贴在页面底色上。
  /// 字号与卡片样式回复区对齐（作者与回复正文 15pt，时间/赞 12pt，楼中楼预览 15pt / 查看全部 13pt），
  /// 保持在主楼正文（17pt）之下。
  ///
  /// 元信息（@ID · 楼层 · 时间 · IP属地）与卡片样式同位置同字号：贴在昵称下方，
  /// 用 [floorMetaLine] + [floorMetaStyle]。两种排版并排看时这一行不该跳位置。
  Widget _buildMerged(
    BuildContext context, {
    required bool showUsername,
    required bool hideMedia,
    required double spacing,
  }) {
    final scheme = context.colorScheme;
    final authorName = remarkNameOf(
      context,
      post.author.id,
      post.author.displayName,
    );
    final meta = floorMetaLine(
      userName: showUsername ? post.author.atUserName : '',
      floor: post.floor,
      time: post.time,
      ipAddress: post.author.ipAddress,
    );
    final showSubPosts = !isFirstFloor && _subPostTotal > 0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onMoreTap == null
          ? null
          : () {
              Haptics.mediumImpact();
              onMoreTap!();
            },
      child: Padding(
        padding: floorMergedPaddingFor(spacing),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: onAuthorTap,
              child: Avatar(url: post.author.portrait, size: 36),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: GestureDetector(
                                onTap: onAuthorTap,
                                child: Text(
                                  authorName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context
                                      .tuneText(
                                        AppTextStyle.subheadline,
                                        FontCategory.author,
                                        emphasized: true,
                                      )
                                      .copyWith(color: scheme.onSurface),
                                ),
                              ),
                            ),
                            if (authorName != post.author.displayName) ...[
                              const SizedBox(width: 4),
                              AuthorRemarkMark(color: scheme.onSurfaceVariant),
                            ],
                            if (_isLz) ...[
                              const SizedBox(width: 6),
                              const FrostedTag(label: '楼主'),
                            ],
                            if (post.author.isBawu) ...[
                              const SizedBox(width: 6),
                              FrostedTag(label: '吧务', color: context.warning),
                            ],
                            // 等级徽标与卡片样式一致：融合样式只是没卡面，不该少信息。
                            if (post.author.levelId > 0) ...[
                              const SizedBox(width: 6),
                              FrostedTag(
                                label: 'Lv.${post.author.levelId}',
                                color: scheme.onSurfaceVariant,
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (onMoreTap != null) ...[
                        const SizedBox(width: 2),
                        _MergedMoreButton(onPressed: onMoreTap!),
                      ],
                    ],
                  ),
                  if (meta.isNotEmpty)
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: floorMetaStyle(context),
                    ),
                  if (leadingTitle.isNotEmpty) ...[
                    SizedBox(height: 6 * spacing),
                    Text(
                      leadingTitle,
                      style: context
                          .tuneText(AppTextStyle.body, FontCategory.title)
                          .copyWith(color: scheme.onSurface),
                    ),
                  ],
                  SizedBox(height: 4 * spacing),
                  _buildContent(context, hideMedia: hideMedia, scheme: scheme),
                  SizedBox(height: 4 * spacing),
                  // 操作行贴右下角：回复在前、点赞在后。两颗按钮的宽度由固定计数位
                  // 保证恒定，所以整行在每一楼都停在同一列。
                  Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (onReplyTap != null) ...[
                          _buildMergedReply(context, scheme),
                          const SizedBox(width: 4),
                        ],
                        _buildMergedAgree(context, scheme),
                      ],
                    ),
                  ),
                  if (showSubPosts) ...[
                    SizedBox(height: 6 * spacing),
                    _buildSubPostsBlock(
                      context,
                      scheme,
                      showUsername: showUsername,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context, {
    required bool hideMedia,
    required ColorScheme scheme,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPress: onCopyTap == null
          ? null
          : () {
              Haptics.selectionClick();
              onCopyTap!();
            },
      child: CollapsibleRichContent(
        nodes: post.content,
        hideMedia: hideMedia,
        style: context
            .tuneText(
              _isMainPost ? AppTextStyle.body : AppTextStyle.subheadline,
              _isMainPost ? FontCategory.body : FontCategory.reply,
            )
            .copyWith(color: scheme.onSurface),
        onLinkTap: onLinkTap,
        onAtTap: onAtTap,
        onImageTap: onImageTap,
        onVideoTap: onVideoTap,
      ),
    );
  }

  /// 楼中楼预览块：卡片与融合样式共用，底色在当前 [SurfaceScope] 抬升一级后，
  /// 再叠一层主题 Monet 主色容器，跟着壁纸取色走。
  Widget _buildSubPostsBlock(
    BuildContext context,
    ColorScheme scheme, {
    required bool showUsername,
  }) {
    final blockLevel = context.surfaceLevel.next;
    final blockBg = monetSubPostSurface(scheme, blockLevel, isM3: context.isM3);
    return FrostedTapSurface(
      onPressed: onSubPostsTap,
      radius: context.corner(AppCorner.md),
      fill: blockBg,
      child: SurfaceScope(
        level: blockLevel,
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < post.subPosts.length; i++) ...[
                  if (i > 0) const SizedBox(height: 6),
                  _SubPostPreviewLine(
                    sub: post.subPosts[i],
                    lzUserId: lzUserId,
                    showUsername: showUsername,
                  ),
                ],
                if (_subPostTotal > post.subPosts.length ||
                    post.subPosts.isEmpty) ...[
                  if (post.subPosts.isNotEmpty) const SizedBox(height: 6),
                  Text(
                    '查看全部 $_subPostTotal 条回复',
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardAgree(BuildContext context, ColorScheme scheme) {
    return PressScale(
      scale: 0.94,
      enabled: onAgreeTap != null,
      child: FrostedTapSurface(
        onPressed: onAgreeTap == null
            ? null
            : () {
                Haptics.lightImpact();
                onAgreeTap!();
              },
        pill: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (context.disableAnimations)
                GlyphIcon(
                  FrostedGlyphs.thumbUp,
                  size: 16,
                  color: post.agree.isAgreed
                      ? scheme.error
                      : scheme.onSurfaceVariant,
                  fill: post.agree.isAgreed ? 1 : 0,
                )
              else
                IconTheme(
                  data: IconThemeData(
                    size: 16,
                    color: post.agree.isAgreed
                        ? scheme.error
                        : scheme.onSurfaceVariant,
                  ),
                  child: AnimatedGlyph(
                    glyph: FrostedGlyphs.thumbUp,
                    filled: post.agree.isAgreed,
                  ),
                ),
              const SizedBox(width: 5),
              // 卡片样式的「赞 / 数字」共用固定字位：有没有计数都不会让旁边那颗
              // 回复按钮左右挪。
              _countSlot(
                width: floorCardCountSlotWidth,
                child: CountRoll(
                  text: post.agree.displayCount > 0
                      ? formatCount(post.agree.displayCount)
                      : '赞',
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(
                        color: post.agree.isAgreed
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 融合样式的回复：与点赞同款文字在前的胶囊，「回复」+ 计数位 + 气泡图标。
  ///
  /// 以前融合样式没有回复入口 —— 只能长按楼层进菜单，而卡片样式一直有这颗按钮。
  Widget _buildMergedReply(BuildContext context, ColorScheme scheme) {
    final color = scheme.onSurfaceVariant;
    final count = replyCount ?? post.subPostNumber;
    final style = AppTextStyle.caption1.of(context).copyWith(color: color);
    return PressScale(
      scale: 0.94,
      child: FrostedTapSurface(
        onPressed: () {
          Haptics.lightImpact();
          onReplyTap!();
        },
        pill: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('回复', style: style),
              _countSlot(
                width: floorCountSlotWidth,
                child: count > 0
                    ? Text(
                        formatCount(count),
                        maxLines: 1,
                        style: style,
                      )
                    : null,
              ),
              const SizedBox(width: 4),
              GlyphIcon(
                FrostedGlyphs.comment,
                size: 16,
                color: color,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 固定宽度的计数位：没有计数就留空，位置不变；数字太长时等比缩一点，不撑宽按钮。
  Widget _countSlot({required Widget? child, required double width}) => SizedBox(
    width: width,
    child: child == null
        ? null
        : FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: child,
          ),
  );

  /// 融合样式的点赞：文字在前、拇指在后，贴在同一行的右端。
  Widget _buildMergedAgree(BuildContext context, ColorScheme scheme) {
    final color = post.agree.isAgreed ? scheme.error : scheme.onSurfaceVariant;
    return PressScale(
      scale: 0.94,
      enabled: onAgreeTap != null,
      child: FrostedTapSurface(
        onPressed: onAgreeTap == null
            ? null
            : () {
                Haptics.lightImpact();
                onAgreeTap!();
              },
        pill: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '赞',
                style: AppTextStyle.caption1.of(context).copyWith(color: color),
              ),
              _countSlot(
                width: floorCountSlotWidth,
                child: post.agree.displayCount > 0
                    ? CountRoll(
                        text: formatCount(post.agree.displayCount),
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: color),
                      )
                    : null,
              ),
              const SizedBox(width: 4),
              if (context.disableAnimations)
                GlyphIcon(
                  FrostedGlyphs.thumbUp,
                  size: 16,
                  color: color,
                  fill: post.agree.isAgreed ? 1 : 0,
                )
              else
                IconTheme(
                  data: IconThemeData(size: 16, color: color),
                  child: AnimatedGlyph(
                    glyph: FrostedGlyphs.thumbUp,
                    filled: post.agree.isAgreed,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 融合样式里紧凑的「…」按钮：图标只占 16dp、外框被夹到 30×22，不把昵称行撑高。
///
/// 它和昵称同一行，默认 40/48 的点击区会把这一行顶高，昵称与下面那行元信息之间就
/// 空出一大截——融合样式没有卡面，这点留白看起来格外明显。
class _MergedMoreButton extends StatelessWidget {
  const _MergedMoreButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 30,
      height: 22,
      child: IconButton(
        onPressed: onPressed,
        tooltip: '更多操作',
        iconSize: 16,
        padding: EdgeInsets.zero,
        icon: GlyphIcon(
          FrostedGlyphs.more,
          size: 16,
          color: context.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SubPostPreviewLine extends StatelessWidget {
  const _SubPostPreviewLine({
    required this.sub,
    required this.lzUserId,
    required this.showUsername,
  });

  final TiebaSubPost sub;
  final int lzUserId;
  final bool showUsername;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final style = context
        .tuneText(AppTextStyle.subheadline, FontCategory.subpost)
        .copyWith(color: scheme.onSurface);
    final emoSize = (style.fontSize ?? 15.0) * 1.25;
    final subAuthorName = remarkNameOf(
      context,
      sub.author.id,
      sub.author.displayName,
    );

    // 楼中楼预览曾经把富文本压成纯串，表情会露出 `#(滑稽)` 这种标记；
    // 这里按节点逐个拼，表情走内联图，拿不到图才退回标记文本。
    final preview = <InlineSpan>[];
    for (final node in sub.content) {
      switch (node) {
        case RichTextNode(:final text):
          preview.add(TextSpan(text: text));
        case RichAtNode(:final text):
          preview.add(TextSpan(text: text));
        case RichLinkNode(:final label):
          preview.add(TextSpan(text: label));
        case RichImageNode():
          preview.add(const TextSpan(text: '[图片]'));
        case RichVideoNode():
          preview.add(const TextSpan(text: '[视频]'));
        case RichVoiceNode():
          preview.add(const TextSpan(text: '[语音]'));
        case RichEmoticonNode(:final id, :final name):
          final url = TiebaEmoticons.urlForId(id);
          if (url.isEmpty) {
            preview.add(TextSpan(text: '#($name)'));
          } else {
            preview.add(
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: TiebaEmoticonImage(
                    url: url,
                    size: emoSize,
                    fallbackName: name,
                    fallbackStyle: style,
                  ),
                ),
              ),
            );
          }
      }
    }

    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(
            text: subAuthorName,
            style: context
                .tuneText(AppTextStyle.subheadline, FontCategory.author)
                .copyWith(color: scheme.primary),
          ),
          if (subAuthorName != sub.author.displayName)
            TextSpan(
              text: ' [备注]',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          if (showUsername && sub.author.atUserName.isNotEmpty)
            TextSpan(
              text: ' ${sub.author.atUserName}',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          if (lzUserId > 0 && sub.author.id == lzUserId)
            TextSpan(
              text: ' [楼主]',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.primary),
            ),
          const TextSpan(text: '：'),
          ...preview,
        ],
      ),
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
    );
  }
}
