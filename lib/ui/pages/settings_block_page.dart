import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/local_db.dart';
import '../../data/settings.dart';
import '../../data/store.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';
import '../widgets/segmented_capsule.dart';

/// 屏蔽设置页：关键词 / 正则 / 用户（优先 UID）/ 贴吧 屏蔽与白名单规则管理。
class SettingsBlockPage extends StatefulWidget {
  const SettingsBlockPage({super.key});

  @override
  State<SettingsBlockPage> createState() => _SettingsBlockPageState();
}

class _SettingsBlockPageState extends State<SettingsBlockPage> {
  final TextEditingController _search = TextEditingController();
  bool _searching = false;
  String _keyword = '';
  int _modeFilter = 0; // 0=全部, 1=屏蔽, 2=白名单

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openEditor({BlockRule? existing}) async {
    final result = await showFloatingDialog<BlockRule>(
      context: context,
      child: _BlockRuleEditorDialog(existing: existing),
    );
    if (result == null || !mounted) return;
    final store = context.read<FrostedStore>();
    if (existing != null && existing.id > 0) {
      await store.updateBlockRule(result);
      if (mounted) showFrostedToast(context, '已更新规则');
    } else {
      await store.addBlockRule(
        type: result.type,
        value: result.value,
        label: result.label,
        isRegex: result.isRegex,
        isWhitelist: result.isWhitelist,
      );
      if (mounted) {
        showFrostedToast(
          context,
          result.isWhitelist ? '已添加白名单规则' : '已添加屏蔽规则',
        );
      }
    }
  }

  String _typeLabel(BlockRule r) {
    final base = switch (r.type) {
      BlockRuleType.keyword => r.isRegex ? '正则' : '关键词',
      BlockRuleType.user => '用户',
      BlockRuleType.forum => '贴吧',
    };
    return r.isWhitelist ? '白名单·$base' : base;
  }

  String? _ruleSubtitle(BlockRule r) {
    if (r.type == BlockRuleType.user && r.label.isNotEmpty) {
      return 'UID ${r.value}';
    }
    if (r.type == BlockRuleType.keyword && r.isRegex) {
      return '正则表达式';
    }
    return null;
  }

  List<BlockRule> _filtered(List<BlockRule> all) {
    final q = _keyword.trim().toLowerCase();
    return [
      for (final r in all)
        if ((_modeFilter == 0 ||
                (_modeFilter == 1 && !r.isWhitelist) ||
                (_modeFilter == 2 && r.isWhitelist)) &&
            (q.isEmpty ||
                r.value.toLowerCase().contains(q) ||
                r.label.toLowerCase().contains(q)))
          r,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final store = context.watch<FrostedStore>();
    final scheme = context.colorScheme;
    final visibleRules = _filtered(store.blocks);

    return FrostedPage(
      title: '屏蔽设置',
      titleWidget: _searching
          ? SearchField(
              controller: _search,
              autofocus: true,
              hintText: '搜索关键词 / 用户 / 贴吧规则',
              onChanged: (v) => setState(() => _keyword = v),
              onSubmitted: () => setState(() => _keyword = _search.text),
            )
          : null,
      actions: _searching
          ? [
              TextButton(
                onPressed: () {
                  _search.clear();
                  setState(() {
                    _searching = false;
                    _keyword = '';
                  });
                },
                child: const Text('取消'),
              ),
            ]
          : [
              if (store.blocks.isNotEmpty)
                IconButton(
                  onPressed: () => setState(() => _searching = true),
                  tooltip: '搜索规则',
                  icon: const GlyphIcon(FrostedGlyphs.search, size: 19),
                ),
              IconButton(
                key: const ValueKey('block-add-button'),
                onPressed: () => _openEditor(),
                tooltip: '添加规则',
                icon: const GlyphIcon(FrostedGlyphs.add, size: 22),
              ),
            ],
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          const FrostedSectionTitle('总开关'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                title: const Text('启用屏蔽规则'),
                subtitle: const Text('作用于信息流、吧主页、帖子楼层与楼中楼'),
                trailing: Switch(
                  value: settings.enableBlock,
                  onChanged: settings.setEnableBlock,
                ),
                onPressed: () => settings.setEnableBlock(!settings.enableBlock),
              ),
              FrostedListRow(
                title: const Text('屏蔽视频贴'),
                subtitle: const Text('在信息流与吧主页自动隐藏视频帖子'),
                trailing: Switch(
                  value: settings.blockVideoThread,
                  onChanged: settings.setBlockVideoThread,
                ),
                onPressed: () =>
                    settings.setBlockVideoThread(!settings.blockVideoThread),
              ),
            ],
          ),
          const FrostedSectionTitle('规则筛选'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FrostedCard(
              child: FrostedSegmentedControl<int>(
                value: _modeFilter,
                onChanged: (v) => setState(() => _modeFilter = v),
                segments: const [(0, '全部'), (1, '屏蔽'), (2, '白名单')],
              ),
            ),
          ),
          FrostedSectionTitle(
            '规则列表（共 ${visibleRules.length} 条 · 点按编辑，右侧删除）',
          ),
          if (visibleRules.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 42),
              child: FrostedEmpty(
                title: store.blocks.isEmpty ? '暂无屏蔽规则' : '没有匹配的规则',
                message: store.blocks.isEmpty
                    ? '点击右上角「+」添加关键词、正则、用户或贴吧规则，支持白名单优先放行'
                    : '换个筛选分类或搜索词试试',
                icon: FrostedGlyphs.shield,
              ),
            )
          else
            FrostedSettingsGroup(
              children: [
                for (final rule in visibleRules)
                  FrostedListRow(
                    leading: FrostedTag(
                      label: _typeLabel(rule),
                      color: rule.isWhitelist ? scheme.primary : scheme.error,
                    ),
                    title: Text(rule.displayTitle),
                    subtitle: _ruleSubtitle(rule) == null
                        ? null
                        : Text(_ruleSubtitle(rule)!),
                    trailing: IconButton(
                      onPressed: () async {
                        await store.removeBlockRule(rule.id);
                        if (context.mounted) showFrostedToast(context, '已删除规则');
                      },
                      tooltip: '删除规则',
                      icon: GlyphIcon(
                        FrostedGlyphs.delete,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    onPressed: () => _openEditor(existing: rule),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _BlockRuleEditorDialog extends StatefulWidget {
  const _BlockRuleEditorDialog({this.existing});

  final BlockRule? existing;

  @override
  State<_BlockRuleEditorDialog> createState() => _BlockRuleEditorDialogState();
}

class _BlockRuleEditorDialogState extends State<_BlockRuleEditorDialog> {
  late BlockRuleType _type = widget.existing?.type ?? BlockRuleType.keyword;
  late bool _isWhitelist = widget.existing?.isWhitelist ?? false;
  late bool _isRegex = widget.existing?.isRegex ?? false;
  late final TextEditingController _value = TextEditingController(
    text: widget.existing?.value ?? '',
  );
  late final TextEditingController _label = TextEditingController(
    text: widget.existing?.label ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    _label.dispose();
    super.dispose();
  }

  void _submit() {
    var actual = _value.text.trim();
    var regex = _type == BlockRuleType.keyword && _isRegex;
    if (_type == BlockRuleType.keyword && actual.startsWith('re:')) {
      regex = true;
      actual = actual.substring(3).trim();
    }
    if (actual.isEmpty) {
      setState(() => _error = '请输入规则内容');
      return;
    }
    if (regex) {
      try {
        RegExp(actual);
      } on FormatException catch (e) {
        setState(() => _error = '正则表达式语法有误：${e.message}');
        return;
      }
    }
    final existing = widget.existing;
    Navigator.of(context).pop(
      BlockRule(
        id: existing?.id ?? 0,
        type: _type,
        value: actual,
        label: _type == BlockRuleType.user ? _label.text.trim() : '',
        isRegex: regex,
        isWhitelist: _isWhitelist,
        createdAt: existing?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final hint = switch (_type) {
      BlockRuleType.keyword => _isRegex ? '输入正则表达式' : '输入关键词（也支持 re: 前缀）',
      BlockRuleType.user => '输入用户 UID（推荐）或昵称',
      BlockRuleType.forum => '输入吧名（不含「吧」字）',
    };

    return AlertDialog(
      title: widget.existing == null ? '添加屏蔽 / 白名单规则' : '编辑规则',
      hasFields: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: _submit,
          child: const Text('保存'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FrostedSegmentedControl<BlockRuleType>(
            value: _type,
            onChanged: (v) => setState(() {
              _type = v;
              if (v != BlockRuleType.keyword) _isRegex = false;
              _error = null;
            }),
            segments: const [
              (BlockRuleType.keyword, '关键词'),
              (BlockRuleType.user, '用户'),
              (BlockRuleType.forum, '贴吧'),
            ],
          ),
          const SizedBox(height: 10),
          FrostedSegmentedControl<bool>(
            value: _isWhitelist,
            onChanged: (v) => setState(() => _isWhitelist = v),
            segments: const [(false, '黑名单屏蔽'), (true, '白名单放行')],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _value,
            autofocus: true,
            decoration: InputDecoration(hintText: hint),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          if (_type == BlockRuleType.user) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _label,
              decoration: const InputDecoration(
                hintText: '备注昵称（可选，仅用于列表展示）',
              ),
            ),
          ],
          if (_type == BlockRuleType.keyword) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '启用正则表达式',
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: scheme.onSurface),
                  ),
                ),
                Switch(
                  value: _isRegex,
                  onChanged: (v) => setState(() {
                    _isRegex = v;
                    _error = null;
                  }),
                ),
              ],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }
}
