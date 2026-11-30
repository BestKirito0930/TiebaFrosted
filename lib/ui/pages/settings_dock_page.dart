import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/dock_tabs.dart';
import '../../data/settings.dart';
import '../dock_tab_ui.dart';
import '../widgets/common.dart';

/// 底栏项目排序页：长按拖动调整「首页 / 动态 / 消息 / 我的」的先后，改动即时生效。
class SettingsDockPage extends StatefulWidget {
  const SettingsDockPage({super.key});

  @override
  State<SettingsDockPage> createState() => _SettingsDockPageState();
}

class _SettingsDockPageState extends State<SettingsDockPage> {
  late List<DockTab> _tabs = List<DockTab>.of(
    context.read<FrostedSettings>().dockTabs,
  );

  void _reorder(int oldIndex, int newIndex) {
    final next = moveDockTab(_tabs, oldIndex, newIndex);
    if (listEquals(next, _tabs)) return;
    setState(() => _tabs = next);
    unawaited(context.read<FrostedSettings>().setDockTabs(next));
  }

  void _reset() {
    final next = List<DockTab>.of(defaultDockTabOrder);
    if (listEquals(next, _tabs)) return;
    setState(() => _tabs = next);
    unawaited(context.read<FrostedSettings>().setDockTabs(next));
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final isDefault = isDefaultDockTabOrder(_tabs);
    // 「动态」入口被收起时，预览与底栏都只剩三格；顺序本身仍完整保留。
    final visibleTabs = settings.hasFeedEntry
        ? _tabs
        : [for (final tab in _tabs) if (tab != DockTab.feed) tab];
    return FrostedPage(
      title: '底栏项目排序',
      actions: [
        if (!isDefault)
          TextButton(onPressed: _reset, child: const Text('重置')),
      ],
      body: PrismReorderableListView(
        itemCount: _tabs.length,
        onReorderItem: _reorder,
        proxyDecorator: commonProxyDecorator,
        padding: EdgeInsets.fromLTRB(
          14,
          pageTopInset(context) + 4,
          14,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        header: _Preview(tabs: visibleTabs, feedHidden: !settings.hasFeedEntry),
        itemBuilder: (context, index) {
          final tab = _tabs[index];
          return Padding(
            key: ValueKey(tab),
            padding: const EdgeInsets.only(bottom: 8),
            child: ReorderDragStartListener(
              index: index,
              child: _DockRow(
                tab: tab,
                position: index + 1,
                hidden: !settings.hasFeedEntry && tab == DockTab.feed,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 顶部的顺序预览：底栏被本页挡住，用一行等宽格子先看效果。
class _Preview extends StatelessWidget {
  const _Preview({required this.tabs, this.feedHidden = false});

  final List<DockTab> tabs;

  /// 「动态」入口被收起时，预览只画真正会出现在底栏的格子。
  final bool feedHidden;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FrostedCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Row(
              children: [
                for (final tab in tabs)
                  Expanded(
                    child: Column(
                      children: [
                        GlyphIcon(
                          tab.glyph,
                          size: 22,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tab.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(color: scheme.onSurface),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              feedHidden
                  ? '预览如上（「动态」入口已在「设置 → 自定义显示」里收起，这一格不会出现在底栏，'
                        '顺序仍然保留）。按住任意一行拖动即可换位。'
                  : '预览如上。按住任意一行拖动即可换位，松手后底栏立即按新顺序排列。',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _DockRow extends StatelessWidget {
  const _DockRow({
    required this.tab,
    required this.position,
    this.hidden = false,
  });

  final DockTab tab;
  final int position;

  /// 该格当前被设置收起（只有「动态」可能），仍留在列表里以便随时恢复。
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Opacity(
      opacity: hidden ? 0.45 : 1,
      child: FrostedCard(
        child: Row(
          children: [
            GlyphIcon(tab.glyph, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tab.label,
                    style: AppTextStyle.body
                        .of(context)
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tab.hint,
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              hidden ? '已隐藏' : '$position',
              style: AppTextStyle.caption1.of(context).copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 6),
            GlyphIcon(
              Glyphs.dragHandle,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
