import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/local_db.dart';
import '../../data/store.dart';
import '../routes.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';
import '../widgets/remote_image.dart';
import '../widgets/segmented_capsule.dart';

/// 本地浏览历史页（帖子 / 贴吧分类，支持关键词搜索、单条删除与一键清空）。
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  int _filterType = 2; // 2=帖子, 1=贴吧
  List<HistoryRecord> _items = [];
  bool _loading = true;
  bool _searching = false;
  String _keyword = '';
  final TextEditingController _controller = TextEditingController();
  Timer? _timer;

  /// 关键词连打时后一次请求可能先返回，只认最近一次。
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_requestSeq;
    final db = context.read<LocalDb>();
    final list = await db.getHistory(type: _filterType, keyword: _keyword);
    if (!mounted || seq != _requestSeq) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  void _switchType(int value) {
    if (value == _filterType) return;
    setState(() {
      _filterType = value;
      _loading = true;
    });
    // 输入框还开着就按新分类重跑同一个关键词。
    unawaited(_load());
  }

  void _openSearch() => setState(() => _searching = true);

  void _closeSearch() {
    _timer?.cancel();
    _controller.clear();
    setState(() {
      _searching = false;
      _keyword = '';
    });
    unawaited(_load());
  }

  void _onQueryChanged(String raw) {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 200), () => _applyQuery(raw));
  }

  void _applyQuery(String raw) {
    _timer?.cancel();
    final next = raw.trim();
    if (!mounted || next == _keyword) return;
    setState(() => _keyword = next);
    unawaited(_load());
  }

  Future<void> _clearAll() async {
    final ok = await showFrostedConfirm(
      context,
      title: '清空浏览历史',
      message: '确定清空当前分类的全部浏览历史？',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    await context.read<LocalDb>().clearHistory(type: _filterType);
    if (_filterType == 1 && mounted) {
      await Provider.of<FrostedStore?>(context, listen: false)
          ?.reloadVisitedForums();
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final searching = _keyword.isNotEmpty;
    return FrostedPage(
      title: '浏览历史',
      titleWidget: _searching
          ? SearchField(
              controller: _controller,
              autofocus: true,
              hintText: _filterType == 1 ? '搜索贴吧记录' : '搜索帖子记录',
              onChanged: _onQueryChanged,
              onSubmitted: () => _applyQuery(_controller.text),
            )
          : null,
      actions: _searching
          ? [
              TextButton(onPressed: _closeSearch, child: const Text('取消')),
            ]
          : [
              IconButton(
                onPressed: _openSearch,
                tooltip: '搜索',
                icon: const GlyphIcon(FrostedGlyphs.search, size: 19),
              ),
              if (_items.isNotEmpty)
                IconButton(
                  onPressed: _clearAll,
                  tooltip: '清空',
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
                value: _filterType,
                onChanged: _switchType,
                segments: const [
                  (2, '帖子'),
                  (1, '贴吧'),
                ],
              ),
            ),
            if (searching && !_loading)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    '找到 ${_items.length} 条匹配记录',
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
            Expanded(
              child: _loading
                  ? const FrostedLoading()
                  : _items.isEmpty
                      ? FrostedEmpty(
                          title: searching ? '没有匹配的历史记录' : '暂无浏览历史',
                          message: searching
                              ? '换个关键词，或切换到另一分类再试'
                              : null,
                          icon: searching
                              ? FrostedGlyphs.search
                              : FrostedGlyphs.clock,
                        )
                      : ListView.separated(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: EdgeInsets.fromLTRB(
                            14,
                            4,
                            14,
                            MediaQuery.paddingOf(context).bottom + 24,
                          ),
                          itemCount: _items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, idx) {
                            final item = _items[idx];
                            return FrostedCard(
                              onPressed: () {
                                if (item.type == 1) {
                                  openForum(context, item.itemId);
                                } else {
                                  final tid = int.tryParse(item.itemId) ?? 0;
                                  if (tid > 0) {
                                    openThread(
                                      context,
                                      threadId: tid,
                                      forumName: item.extra,
                                      initialTitle: item.title,
                                    );
                                  }
                                }
                              },
                              onLongPress: () async {
                                final db = context.read<LocalDb>();
                                final store = Provider.of<FrostedStore?>(
                                  context,
                                  listen: false,
                                );
                                await db.deleteHistory(item.type, item.itemId);
                                if (item.type == 1) {
                                  await store?.reloadVisitedForums();
                                }
                                await _load();
                              },
                              child: Row(
                                children: [
                                  if (item.type == 1)
                                    RemoteImage(
                                      url: item.avatar,
                                      width: 40,
                                      height: 40,
                                      radius: context.corner(AppCorner.sm + 2),
                                    )
                                  else
                                    Avatar(url: item.avatar, size: 36),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _highlightedTitle(
                                          item.title,
                                          AppTextStyle.subheadline
                                              .of(context)
                                              .copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          joinMeta([
                                            item.subtitle,
                                            formatTiebaTime(item.timestamp),
                                          ]),
                                          style: AppTextStyle.caption1
                                              .of(context)
                                              .copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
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

  /// 命中处用主题色标出，没命中就退回普通文本。
  Widget _highlightedTitle(String text, TextStyle style) {
    final keyword = _keyword;
    final hit = keyword.isEmpty
        ? -1
        : text.toLowerCase().indexOf(keyword.toLowerCase());
    if (hit < 0) {
      return Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final end = hit + keyword.length;
    return Text.rich(
      TextSpan(
        children: [
          if (hit > 0) TextSpan(text: text.substring(0, hit)),
          TextSpan(
            text: text.substring(hit, end),
            style: style.copyWith(
              color: context.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (end < text.length) TextSpan(text: text.substring(end)),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}
