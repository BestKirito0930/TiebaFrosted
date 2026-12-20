import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/repo.dart';
import 'common.dart';
import 'glyphs.dart';
import 'remote_image.dart';

/// `@提及` 选人弹窗：优先展示本帖参与者（候选列表），同时支持直接搜索全站吧友。
///
/// 返回选中的用户名（贴吧 `@` 语法优先使用 `name`，缺失时退回 `nameShow`）。
Future<String?> showAtMentionPicker(
  BuildContext context, {
  List<TiebaUser> candidates = const [],
}) {
  return showFloatingDialog<String>(
    context: context,
    child: _AtMentionDialog(candidates: candidates),
  );
}

class _AtMentionDialog extends StatefulWidget {
  const _AtMentionDialog({required this.candidates});

  final List<TiebaUser> candidates;

  @override
  State<_AtMentionDialog> createState() => _AtMentionDialogState();
}

class _AtMentionDialogState extends State<_AtMentionDialog> {
  final TextEditingController _search = TextEditingController();
  String _keyword = '';
  List<SearchUserItem> _remote = [];
  bool _loading = false;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    setState(() => _keyword = raw.trim());
    _debounce?.cancel();
    if (_keyword.isEmpty) {
      setState(() {
        _remote = [];
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), _searchRemote);
  }

  Future<void> _searchRemote() async {
    final q = _keyword;
    if (q.isEmpty || !mounted) return;
    TiebaRepo? repo;
    try {
      repo = context.read<TiebaRepo>();
    } on Object {
      return;
    }
    setState(() => _loading = true);
    try {
      final res = await repo.searchUser(q);
      if (!mounted || _keyword != q) return;
      setState(() {
        _remote = res;
        _loading = false;
      });
    } on Object {
      if (mounted && _keyword == q) setState(() => _loading = false);
    }
  }

  List<({String mentionName, String displayName, String portrait})>
  get _items {
    final q = _keyword.toLowerCase();
    final out = <({String mentionName, String displayName, String portrait})>[];
    final seen = <String>{};

    for (final u in widget.candidates) {
      final mention = u.name.trim().isNotEmpty ? u.name.trim() : u.displayName;
      if (mention.isEmpty) continue;
      if (q.isNotEmpty &&
          !u.displayName.toLowerCase().contains(q) &&
          !mention.toLowerCase().contains(q)) {
        continue;
      }
      if (seen.add(mention.toLowerCase())) {
        out.add((
          mentionName: mention,
          displayName: u.displayName,
          portrait: u.portrait,
        ));
      }
    }
    for (final u in _remote) {
      final mention = u.name.trim().isNotEmpty ? u.name.trim() : u.displayName;
      if (mention.isEmpty) continue;
      if (seen.add(mention.toLowerCase())) {
        out.add((
          mentionName: mention,
          displayName: u.displayName,
          portrait: u.portrait,
        ));
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final items = _items;

    return AlertDialog(
      title: '@提及吧友',
      hasFields: true,
      actions: [
        if (_keyword.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.of(context).pop(_keyword),
            child: Text('直接 @$_keyword'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
      child: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SearchField(
              controller: _search,
              autofocus: true,
              hintText: '搜索吧友昵称或用户名',
              onChanged: _onQueryChanged,
              onSubmitted: () => unawaited(_searchRemote()),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: _loading && items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: FrostedLoading(),
                    )
                  : items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        _keyword.isEmpty ? '输入昵称或用户名搜索吧友' : '未找到匹配吧友，可直接点左下角 @输入词',
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 4),
                      itemBuilder: (context, idx) {
                        final item = items[idx];
                        return FrostedListRow(
                          leading: item.portrait.isNotEmpty
                              ? Avatar(url: item.portrait, size: 30)
                              : const GlyphIcon(FrostedGlyphs.person, size: 20),
                          title: Text(item.displayName),
                          subtitle: item.mentionName != item.displayName
                              ? Text('@${item.mentionName}')
                              : null,
                          onPressed: () =>
                              Navigator.of(context).pop(item.mentionName),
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
