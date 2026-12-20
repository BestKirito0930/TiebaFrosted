import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/draft_meta.dart';
import '../../data/local_db.dart';
import '../routes.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';
import '../widgets/segmented_capsule.dart';

/// 本地草稿箱：集中管理发帖、回帖与私信自动暂存的草稿，点按即可续写。
class DraftsPage extends StatefulWidget {
  const DraftsPage({super.key});

  @override
  State<DraftsPage> createState() => _DraftsPageState();
}

class _DraftsPageState extends State<DraftsPage> {
  List<({DraftRecord record, DraftMeta meta})> _items = [];
  bool _loading = true;
  int _filter = 0; // 0=全部, 1=发帖, 2=回帖, 3=私信

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
  }

  Future<void> _load() async {
    final rows = await context.read<LocalDb>().getAllDrafts();
    if (!mounted) return;
    setState(() {
      _items = [for (final r in rows) (record: r, meta: DraftMeta.parse(r))];
      _loading = false;
    });
  }

  List<({DraftRecord record, DraftMeta meta})> get _visible {
    if (_filter == 0) return _items;
    final target = switch (_filter) {
      1 => DraftKind.newThread,
      2 => DraftKind.reply,
      _ => DraftKind.privateMessage,
    };
    return [for (final e in _items) if (e.meta.kind == target) e];
  }

  Future<void> _resume(DraftRecord record, DraftMeta meta) async {
    switch (meta.kind) {
      case DraftKind.newThread:
        if (meta.forumId <= 0) {
          showFrostedToast(context, '缺少贴吧信息，请进对应贴吧续写', level: BannerLevel.error);
          return;
        }
        await openComposeThread(
          context,
          forumId: meta.forumId,
          forumName: meta.forumName,
        );
      case DraftKind.reply:
        if (meta.threadId <= 0) {
          showFrostedToast(context, '缺少帖子信息，无法打开回复框', level: BannerLevel.error);
          return;
        }
        if (meta.forumId > 0) {
          await openReply(
            context,
            forumId: meta.forumId,
            forumName: meta.forumName,
            threadId: meta.threadId,
            quotePostId: meta.quotePostId > 0 ? meta.quotePostId : null,
            quoteFloor: meta.quoteFloor > 0 ? meta.quoteFloor : null,
            subPostId: meta.subPostId > 0 ? meta.subPostId : null,
            replyUid: meta.replyUid > 0 ? meta.replyUid : null,
            replyUserName: meta.replyUserName.isNotEmpty
                ? meta.replyUserName
                : null,
          );
        } else {
          // 旧草稿未记录 forumId 时直接跳进原帖，方便用户续写。
          await openThread(
            context,
            threadId: meta.threadId,
            forumName: meta.forumName,
            initialTitle: meta.threadTitle,
          );
        }
      case DraftKind.privateMessage:
        if (meta.peerUid <= 0) {
          showFrostedToast(context, '缺少私信对象信息', level: BannerLevel.error);
          return;
        }
        await openPrivateChat(
          context,
          uid: meta.peerUid,
          nameShow: meta.peerName,
          portrait: meta.peerPortrait,
        );
    }
    if (mounted) await _load();
  }

  Future<void> _deleteOne(DraftRecord record) async {
    await context.read<LocalDb>().deleteDraft(record.key);
    await _load();
    if (mounted) showFrostedToast(context, '已删除草稿');
  }

  Future<void> _clearAll() async {
    final ok = await showFrostedConfirm(
      context,
      title: '清空草稿箱',
      message: '确定删除全部 ${_items.length} 条本地草稿？删除后无法恢复。',
      confirmText: '清空',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    await context.read<LocalDb>().clearDrafts();
    await _load();
    if (mounted) showFrostedToast(context, '已清空草稿箱');
  }

  Color _tagColor(ColorScheme scheme, DraftKind kind) => switch (kind) {
    DraftKind.newThread => scheme.primary,
    DraftKind.reply => scheme.secondary,
    DraftKind.privateMessage => scheme.tertiary,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final visible = _visible;

    return FrostedPage(
      title: '草稿箱',
      actions: [
        if (_items.isNotEmpty)
          IconButton(
            onPressed: _clearAll,
            tooltip: '清空草稿',
            icon: const GlyphIcon(FrostedGlyphs.delete, size: 19),
          ),
      ],
      body: Padding(
        padding: EdgeInsets.only(top: pageTopInset(context)),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
              child: FrostedSegmentedControl<int>(
                value: _filter,
                onChanged: (v) => setState(() => _filter = v),
                segments: const [
                  (0, '全部'),
                  (1, '发帖'),
                  (2, '回帖'),
                  (3, '私信'),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const FrostedLoading()
                  : visible.isEmpty
                  ? FrostedEmpty(
                      title: _items.isEmpty ? '草稿箱是空的' : '该分类下暂无草稿',
                      message: '发帖、回帖或私信输入一半退出时会自动保存在这里',
                      icon: FrostedGlyphs.draft,
                    )
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        14,
                        4,
                        14,
                        MediaQuery.paddingOf(context).bottom + 24,
                      ),
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final entry = visible[idx];
                        final r = entry.record;
                        final meta = entry.meta;
                        final preview = r.content.trim().isNotEmpty
                            ? r.content.trim()
                            : r.title.trim();
                        return FrostedCard(
                          onPressed: () => unawaited(_resume(r, meta)),
                          onLongPress: () => unawaited(_deleteOne(r)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  FrostedTag(
                                    label: meta.kind.label,
                                    color: _tagColor(scheme, meta.kind),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      meta.targetLabel(r),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyle.subheadline
                                          .of(context)
                                          .copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: scheme.onSurface,
                                          ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => unawaited(_deleteOne(r)),
                                    tooltip: '删除草稿',
                                    icon: GlyphIcon(
                                      FrostedGlyphs.delete,
                                      size: 16,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              if (preview.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  preview,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyle.body
                                      .of(context)
                                      .copyWith(color: scheme.onSurfaceVariant),
                                ),
                              ],
                              const SizedBox(height: 6),
                              Text(
                                '保存于 ${formatTiebaTime(r.updatedAt)}',
                                style: AppTextStyle.caption1
                                    .of(context)
                                    .copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
