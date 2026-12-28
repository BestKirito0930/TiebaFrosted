import 'dart:async';

import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/html_text.dart';
import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/settings.dart';
import '../../data/store.dart';
import '../routes.dart';
import '../theme.dart';
import '../thread_images.dart';
import '../widgets/common.dart';
import '../widgets/copy_dialog.dart';
import '../widgets/glyphs.dart';
import '../widgets/post_tile.dart';
import '../widgets/press_scale.dart';
import '../widgets/refresh.dart';
import '../widgets/subpost_tile.dart';

/// 楼中楼详情页（点击楼中楼评论或底栏回复条均弹出半屏回复框）。
class SubPostsPage extends StatefulWidget {
  const SubPostsPage({
    super.key,
    required this.threadId,
    required this.postId,
    this.forumId = 0,
    this.forumName = '',
    this.lzUserId = 0,
    this.subPostId = 0,
    this.tbs = '',
    this.initialPost,
  });

  final int threadId;
  final int postId;
  final int forumId;
  final String forumName;
  final int lzUserId;
  final int subPostId;
  final String tbs;
  final TiebaPost? initialPost;

  @override
  State<SubPostsPage> createState() => _SubPostsPageState();
}

class _SubPostsPageState extends State<SubPostsPage> {
  final ScrollController _scroll = ScrollController();

  TiebaPost? _parentPost;
  List<TiebaSubPost> _subPosts = [];
  TiebaPageInfo _pageInfo = const TiebaPageInfo();
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  String _tbs = '';
  String? _error;

  /// 下一页失败：底部显示重试入口，避免停在第一批回复上没有任何提示。
  String? _loadMoreError;

  @override
  void initState() {
    super.initState();
    _parentPost = widget.initialPost;
    _tbs = widget.tbs;
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_load(refresh: true));
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// `pb/floor` 的 `has_more` 常年回 0，只有 `total_page` 是准的（例如 99 页）；
  /// 只看 `has_more` 会让楼中楼永远停在前 30 条。
  bool get _hasMore => _pageInfo.hasMoreAfter(_page);

  bool _loadMoreQueued = false;

  void _onScroll() {
    if (!_scroll.hasClients || _loadMoreQueued) return;
    if (_scroll.offset < _scroll.position.maxScrollExtent - 300) return;
    if (_loading || _loadingMore || _loadMoreError != null) return;
    if (!_hasMore) return;
    _loadMoreQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreQueued = false;
      if (!mounted || _loading || _loadingMore || _loadMoreError != null) {
        return;
      }
      if (!_hasMore) return;
      unawaited(_load(refresh: false));
    });
  }

  Future<void> _load({required bool refresh}) async {
    if (refresh) {
      setState(() {
        _loading = _subPosts.isEmpty;
        _error = null;
        _loadMoreError = null;
      });
    } else {
      setState(() {
        _loadingMore = true;
        _loadMoreError = null;
      });
    }

    try {
      final nextPage = refresh ? 1 : _page + 1;
      final res = await context.read<TiebaRepo>().getSubPosts(
        threadId: widget.threadId,
        postId: widget.postId,
        subPostId: refresh ? widget.subPostId : 0,
        page: nextPage,
        forumId: widget.forumId,
      );
      if (!mounted) return;
      setState(() {
        if (res.post != null) _parentPost = res.post;
        if (res.tbs.isNotEmpty) _tbs = res.tbs;
        _pageInfo = res.page;
        if (refresh) {
          _subPosts = res.subPosts;
        } else {
          final seen = _subPosts.map((e) => e.id).toSet();
          _subPosts = [
            ..._subPosts,
            for (final s in res.subPosts)
              if (seen.add(s.id)) s,
          ];
        }
        // 至少推进到刚请求的那一页：服务端回显旧页码时不至于反复拉同一页。
        final echoed = res.page.currentPage;
        _page = refresh
            ? (echoed > 0 ? echoed : nextPage)
            : (echoed > nextPage ? echoed : nextPage);
        _loading = false;
        _loadingMore = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = cleanError(e);
        if (!refresh) _loadMoreError = _error;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  /// 主楼楼层 + 已加载楼中楼的图片，按楼层顺序摊平。
  List<RichImageNode> get _subPostImages =>
      imagesInSubPosts(_parentPost, _subPosts);

  /// 点任意一张图都进同一个看图页：左滑就是下一层楼的那张图。
  void _openSubPostImage(List<RichImageNode> images, int index) {
    final all = _subPostImages;
    openImageViewer(
      context,
      images: all.isEmpty ? images : all,
      initialIndex: threadImageIndex(all, images, index),
      hasMore: _hasMore,
      onLoadMore: _loadMoreSubPostImages,
    );
  }

  /// 看图页滑到末尾时调用：把下一批楼中楼拉进来，只回传新增的图片。
  ///
  /// 一页可能全是文字，所以最多连着补几页，直到真的补出图片或后面没有了。
  Future<({List<RichImageNode> images, bool hasMore})>
  _loadMoreSubPostImages() async {
    for (var attempt = 0; attempt < 5; attempt++) {
      if (!_hasMore) break;
      final before = _subPostImages.length;
      await _load(refresh: false);
      if (!mounted || _loadMoreError != null) break;
      final all = _subPostImages;
      if (all.length > before) {
        return (images: all.sublist(before), hasMore: _hasMore);
      }
    }
    return (images: const <RichImageNode>[], hasMore: _hasMore);
  }

  Future<void> _openSubPostReply({TiebaSubPost? target}) async {
    if (context.read<FrostedSettings>().hideReplyComposer) {
      showFrostedToast(context, '回帖入口已隐藏，可在「设置 → 浏览与显示 → 隐藏回帖功能」重新开启');
      return;
    }
    if (!await ensureLoggedIn(context, reason: '登录后即可回复楼中楼')) return;
    if (!mounted) return;
    final parent = _parentPost;
    final preview = target != null
        ? richTextToPlainText(target.content).trim()
        : (parent != null ? richTextToPlainText(parent.content).trim() : '');
    final ok = await openReply(
      context,
      forumId: widget.forumId,
      forumName: widget.forumName,
      threadId: widget.threadId,
      quotePostId: widget.postId,
      quoteFloor: target == null ? parent?.floor : null,
      quotePreview: preview.isNotEmpty ? preview : null,
      subPostId: target?.id,
      replyUid: target?.author.id ?? parent?.author.id,
      replyUserName: target?.author.displayName ?? parent?.author.displayName,
      tbs: _tbs,
    );
    if (ok == true && mounted) {
      unawaited(_load(refresh: true));
    }
  }

  Future<void> _toggleSubAgree(int idx) async {
    if (!await ensureLoggedIn(context, reason: '登录后即可点赞')) return;
    if (!mounted) return;
    final sub = _subPosts[idx];
    final nextAgree = !sub.agree.isAgreed;
    setState(
      () => _subPosts[idx] = sub.copyWith(agree: sub.agree.toggleAgree()),
    );
    try {
      await context.read<TiebaRepo>().opAgree(
        threadId: widget.threadId,
        postId: sub.id,
        agree: nextAgree,
        objType: 2,
        agreeType: 2,
      );
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _subPosts[idx] = sub);
      showFrostedToast(context, cleanError(e), level: BannerLevel.error);
    }
  }

  Future<void> _toggleSubDisagree(int idx) async {
    if (!await ensureLoggedIn(context, reason: '登录后即可表态')) return;
    if (!mounted) return;
    final sub = _subPosts[idx];
    final nextDisagree = !sub.agree.isDisagreed;
    setState(
      () => _subPosts[idx] = sub.copyWith(agree: sub.agree.toggleDisagree()),
    );
    try {
      await context.read<TiebaRepo>().opAgree(
        threadId: widget.threadId,
        postId: sub.id,
        agree: nextDisagree,
        objType: 2,
        agreeType: 5,
      );
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _subPosts[idx] = sub);
      showFrostedToast(context, cleanError(e), level: BannerLevel.error);
    }
  }

  /// 长按楼中楼复制这条回复的纯文字；点按仍是「回复此人」。
  Future<void> _copySubPost(TiebaSubPost sub) =>
      showCopyTextDialog(context, richTextToPlainText(sub.content));

  /// 长按菜单：复制 / 回复 / 备注 / 删除。
  ///
  /// 删除的可见性跟楼层一致：自己发的那条，或者自己是本帖楼主。
  Future<void> _showSubActions(TiebaSubPost sub) async {
    final store = context.read<FrostedStore>();
    final myUid = int.tryParse(store.uid) ?? 0;
    final mine = myUid > 0 && sub.author.id == myUid;
    final threadMine = myUid > 0 && widget.lzUserId == myUid;
    final remark = store.remarkFor(sub.author.id);
    final authorName = store.nameFor(sub.author.id, sub.author.displayName);
    final picked = await showFrostedChoices<String>(
      context,
      title: authorName,
      choices: [
        const FrostedChoice(value: 'reply', label: '回复此人'),
        const FrostedChoice(value: 'copy', label: '复制这条回复'),
        if (!mine)
          FrostedChoice(
            value: 'remark',
            label: remark.isEmpty ? '备注该用户' : '修改备注',
            subtitle: remark.isEmpty ? null : '当前备注：$remark',
          ),
        if (mine || threadMine)
          const FrostedChoice(
            value: 'delete',
            label: '删除这条回复',
            destructive: true,
          ),
      ],
    );
    if (picked == null || !mounted) return;
    switch (picked) {
      case 'reply':
        await _openSubPostReply(target: sub);
      case 'copy':
        await _copySubPost(sub);
      case 'remark':
        await _editUserRemark(sub);
      case 'delete':
        await _deleteSubPost(sub, mine: mine);
    }
  }

  Future<void> _editUserRemark(TiebaSubPost sub) async {
    final uid = sub.author.id;
    if (uid <= 0) {
      showFrostedToast(context, '还没拿到这个人的 UID', level: BannerLevel.error);
      return;
    }
    final store = context.read<FrostedStore>();
    final text = await showFrostedInputDialog(
      context,
      title: '备注 ${sub.author.displayName}',
      initial: store.remarkFor(uid),
      hint: '留空则清除备注',
      confirmText: '保存',
    );
    if (text == null || !mounted) return;
    await store.setRemark(uid: uid, remark: text);
    if (!mounted) return;
    final next = text.trim();
    showFrostedToast(context, next.isEmpty ? '已清除备注' : '备注已保存：$next');
  }

  Future<void> _deleteSubPost(TiebaSubPost sub, {required bool mine}) async {
    final threadMine =
        !mine &&
        widget.lzUserId > 0 &&
        widget.lzUserId ==
            (int.tryParse(context.read<FrostedStore>().uid) ?? 0);
    final ok = await showFrostedConfirm(
      context,
      title: '删除这条回复？',
      message: mine
          ? '删除后无法恢复'
          : threadMine
          ? '以楼主身份删除这条回复，删除后无法恢复'
          : '删除后无法恢复',
      confirmText: '删除',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    try {
      // 楼中楼在 delpost 里就是「pid = 楼中楼的 id」，src/isfloor 用不到楼层那套。
      await context.read<TiebaRepo>().deletePost(
        forumId: widget.forumId,
        forumName: widget.forumName,
        threadId: widget.threadId,
        postId: sub.id,
        mine: mine,
        tbsOverride: _tbs.isEmpty ? null : _tbs,
      );
      if (!mounted) return;
      setState(() => _subPosts.removeWhere((s) => s.id == sub.id));
      showFrostedToast(context, '已删除');
    } on Object catch (e) {
      if (mounted) {
        showFrostedToast(context, cleanError(e), level: BannerLevel.error);
      }
    }
  }

  /// 下一页失败时的手动重试入口。
  Widget _buildLoadMoreRetry(BuildContext context, ColorScheme scheme) {
    return Center(
      child: PressScale(
        scale: 0.98,
        child: FrostedTapSurface(
          onPressed: () => unawaited(_load(refresh: false)),
          pill: true,
          fill: context.surfaceLevel.next.colorOf(scheme),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GlyphIcon(
                  FrostedGlyphs.refresh,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  '加载失败，点击重试',
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final floorNum = _parentPost?.floor ?? 0;
    final title = floorNum > 0 ? '$floorNum楼的回复' : '楼中楼';
    final scheme = context.colorScheme;
    final (
      :commentStyle,
      :hideReplyComposer,
      :showUsername,
      :hideMedia,
      :commentSpacing,
    ) = context
        .select<
          FrostedSettings,
          ({
            CommentStyle commentStyle,
            bool hideReplyComposer,
            bool showUsername,
            bool hideMedia,
            double commentSpacing,
          })
        >(
          (s) => (
            commentStyle: s.commentStyle,
            hideReplyComposer: s.hideReplyComposer,
            showUsername: s.showBothUsernameAndNickname,
            hideMedia: s.hideMedia,
            commentSpacing: s.commentSpacing,
          ),
        );
    final merged = commentStyle == CommentStyle.merged;
    final bottom = MediaQuery.paddingOf(context).bottom;
    // 融合模式下，展开页顶部的首层评论保留卡片容器，和下方更轻的二级回复
    // 拉开层次；卡片模式维持原来的每层独立卡片。
    final parentCommentStyle = merged ? CommentStyle.card : commentStyle;
    final nestedReplyLevel = context.surfaceLevel.next;
    final nestedReplyFill = monetSubPostSurface(
      scheme,
      nestedReplyLevel,
      isM3: context.isM3,
    );

    Widget buildSubPostTile(int i) {
      final sub = _subPosts[i];
      return SubPostTile(
        key: ValueKey('sub-${sub.id}'),
        subPost: sub,
        lzUserId: widget.lzUserId,
        commentStyle: commentStyle,
        showUsername: showUsername,
        onAuthorTap: sub.author.id > 0
            ? () => openUserProfile(
                context,
                uid: sub.author.id,
                portrait: sub.author.portrait,
                initialName: sub.author.displayName,
              )
            : null,
        onReplyTap: hideReplyComposer
            ? null
            : () => unawaited(_openSubPostReply(target: sub)),
        onLongPress: () => unawaited(_showSubActions(sub)),
        onAgreeTap: () => _toggleSubAgree(i),
        onDisagreeTap: () => _toggleSubDisagree(i),
        onLinkTap: (url) => openTiebaUrl(context, url),
        onAtTap: (uid, name) =>
            openUserProfile(context, uid: uid, initialName: name),
        onImageTap: _openSubPostImage,
      );
    }

    return FrostedPage(
      title: title,
      resizeToAvoidBottomInset: false,
      // 「隐藏回帖功能」时整条输入栏收起，楼中楼只看不写。
      foot: hideReplyComposer
          ? null
          : FrostedBlurBar(
              isBottomBar: true,
              child: Padding(
                padding: EdgeInsets.fromLTRB(14, 8, 14, bottom + 8),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: SizedBox(
                      width: double.infinity,
                      child: PressScale(
                        scale: 0.98,
                        child: FrostedTapSurface(
                          key: const ValueKey('subposts-reply-bar'),
                          onPressed: () => unawaited(_openSubPostReply()),
                          pill: true,
                          fill: SurfaceLevel.card.colorOf(scheme),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                GlyphIcon(
                                  FrostedGlyphs.comment,
                                  size: 16,
                                  color: scheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  floorNum > 0 ? '回复 $floorNum楼...' : '回复楼层...',
                                  style: AppTextStyle.subheadline
                                      .of(context)
                                      .copyWith(color: scheme.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
      body: FrostedRefresh(
        topInset: pageTopInset(context),
        onRefresh: () => _load(refresh: true),
        child: _loading && _subPosts.isEmpty
            ? const FrostedLoading(label: '加载楼中楼...')
            : _error != null && _subPosts.isEmpty
            ? FrostedEmpty(
                title: '加载失败',
                message: _error,
                icon: FrostedGlyphs.comment,
                action: FilledButton(
                  onPressed: () => _load(refresh: true),
                  child: const Text('重试'),
                ),
              )
            : CustomScrollView(
                controller: _scroll,
                scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      14,
                      pageTopInset(context) + 8,
                      14,
                      0,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_parentPost != null) ...[
                            PostTile(
                              key: const ValueKey('subposts-parent-floor'),
                              post: _parentPost!.copyWith(subPosts: const []),
                              lzUserId: widget.lzUserId,
                              isFirstFloor: true,
                              commentStyle: parentCommentStyle,
                              spacing: commentSpacing,
                              showUsername: showUsername,
                              hideMedia: hideMedia,
                              onAuthorTap: _parentPost!.author.id > 0
                                  ? () => openUserProfile(
                                      context,
                                      uid: _parentPost!.author.id,
                                      portrait: _parentPost!.author.portrait,
                                      initialName:
                                          _parentPost!.author.displayName,
                                    )
                                  : null,
                              onLinkTap: (url) => openTiebaUrl(context, url),
                              onImageTap: _openSubPostImage,
                            ),
                            const SizedBox(height: 12),
                          ],
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 8),
                            child: Text(
                              '共 ${_pageInfo.totalCount > 0 ? _pageInfo.totalCount : _subPosts.length} 条楼中楼',
                              style: AppTextStyle.footnote
                                  .of(context)
                                  .copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_subPosts.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 36,
                        ),
                        child: FrostedEmpty(
                          title: '暂无楼中楼回复',
                          icon: FrostedGlyphs.comment,
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      // 融合模式下二级回复收进一块更轻的内层面板：统一底色、
                      // 圆角和内边距，行内不再套卡片；不靠固定左缩进，平板同样适用。
                      sliver: merged
                          ? DecoratedSliver(
                              key: const ValueKey('merged-subposts-nested'),
                              decoration: ShapeDecoration(
                                color: nestedReplyFill,
                                shape: styleShape(
                                  context,
                                  AppCorner.md,
                                  side: context.isM3
                                      ? m3ReadingBorderSide(
                                          context,
                                          fill: nestedReplyFill,
                                        )
                                      : BorderSide.none,
                                ),
                              ),
                              sliver: SliverPadding(
                                padding: const EdgeInsets.all(10),
                                sliver: SliverList.separated(
                                  itemCount: _subPosts.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 12),
                                  itemBuilder: (context, i) => SurfaceScope(
                                    level: nestedReplyLevel,
                                    child: buildSubPostTile(i),
                                  ),
                                ),
                              ),
                            )
                          : SliverList.separated(
                              itemCount: _subPosts.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, i) => buildSubPostTile(i),
                            ),
                    ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        14,
                        _loadingMore ? 16 : 8,
                        14,
                        bottom + 96,
                      ),
                      child: _loadingMore
                          ? const FrostedLoading()
                          : _loadMoreError != null
                          ? _buildLoadMoreRetry(context, scheme)
                          : (!_hasMore && _subPosts.isNotEmpty)
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Center(
                                child: Text(
                                  '— 到底了 —',
                                  style: AppTextStyle.caption1
                                      .of(context)
                                      .copyWith(color: scheme.onSurfaceVariant),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
