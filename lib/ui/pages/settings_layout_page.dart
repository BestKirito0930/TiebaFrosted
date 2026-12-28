import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/platform.dart';
import '../../data/dock_tabs.dart';
import '../../data/settings.dart';
import '../routes.dart';
import '../widgets/common.dart';

/// 布局与导航：屏幕形态、底栏样式与排序、滚动显隐和预测性返回。
class SettingsLayoutPage extends StatelessWidget {
  const SettingsLayoutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final isM3 = settings.isM3;
    return FrostedPage(
      title: '布局与导航',
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          const FrostedSectionTitle('屏幕形态'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.tablet, size: 20),
                title: const Text('平板模式'),
                subtitle: Text(_tabletSummary(context, settings)),
                trailing: Switch(
                  value: context.usesNavigationRail,
                  onChanged: (on) => settings.setTabletLayout(
                    on ? TabletLayout.tablet : TabletLayout.phone,
                  ),
                ),
                onPressed: () => _pickTabletLayout(context, settings),
              ),
            ],
          ),
          const FrostedSectionTitle('底栏与导航'),
          FrostedSettingsGroup(
            children: [
              if (isM3) ...[
                FrostedListRow(
                  leading: const GlyphIcon(SettingsGlyphs.dock, size: 20),
                  title: const Text('M3 底栏形态'),
                  subtitle: Text(
                    '当前：${settings.m3DockLayout.label}（Prism 底栏与液态玻璃参数已保留）',
                  ),
                  trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                  onPressed: () => _pickM3DockLayout(context, settings),
                ),
                FrostedListRow(
                  leading: const GlyphIcon(SettingsGlyphs.dock, size: 20),
                  title: const Text('底栏样式与预览'),
                  subtitle: const Text('统一采用贴底标准底栏 · 点击查看真实底栏预览'),
                  trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                  onPressed: () => openSettingsDockStyle(context),
                ),
              ] else ...[
                FrostedListRow(
                  leading: const GlyphIcon(SettingsGlyphs.dock, size: 20),
                  title: const Text('底栏样式'),
                  subtitle: Text(
                    settings.dockLayout == DockLayout.fixed
                        ? '固定式 · 通栏贴底，选中格戴强调色'
                        : '悬浮式 · 胶囊浮在内容上，四周留白',
                  ),
                  trailing: Switch(
                    value: settings.dockLayout == DockLayout.fixed,
                    onChanged: (fixed) => settings.setDockLayout(
                      fixed ? DockLayout.fixed : DockLayout.floating,
                    ),
                  ),
                  onPressed: () => openSettingsDockStyle(context),
                ),
                FrostedListRow(
                  leading: const GlyphIcon(SettingsGlyphs.dock, size: 20),
                  title: const Text('液态玻璃样式'),
                  subtitle: Text(
                    '${dockGlassSummary(glassEnabled: settings.liquidGlass != LiquidGlassLevel.off, style: settings.dockGlassStyle, frost: settings.dockFrostAmount, refraction: settings.dockRefractionAmount)} · 顶栏与底栏同步',
                  ),
                  trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                  onPressed: () => openDockGlassSettings(context),
                ),
              ],
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.grid, size: 20),
                title: const Text('底栏项目排序'),
                subtitle: Text(
                  settings.hideFeedEntry
                      ? '当前：${settings.visibleDockTabs.map((t) => t.label).join(' · ')}（动态已隐藏）'
                      : isDefaultDockTabOrder(settings.dockTabs)
                      ? '默认：首页 · 动态 · 消息 · 我的'
                      : '当前：${settings.dockTabs.map((t) => t.label).join(' · ')}',
                ),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () => openSettingsDock(context),
              ),
            ],
          ),
          const FrostedSectionTitle('滚动显隐'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.arrowUp, size: 20),
                title: const Text('滚动时自动隐藏顶栏'),
                subtitle: const Text('向下浏览时收起顶栏，回滑或到顶时重新出现'),
                trailing: Switch(
                  value: settings.autoHideBars,
                  onChanged: settings.setAutoHideBars,
                ),
                onPressed: () =>
                    settings.setAutoHideBars(!settings.autoHideBars),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.arrowForward, size: 20),
                title: const Text('滚动时自动隐藏底栏'),
                subtitle: const Text('底栏跟着向下滑走，回滑或到顶时回来；关掉则底栏常驻'),
                trailing: Switch(
                  value: settings.autoHideBottomBar,
                  onChanged: settings.setAutoHideBottomBar,
                ),
                onPressed: () =>
                    settings.setAutoHideBottomBar(!settings.autoHideBottomBar),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.arrowUp, size: 20),
                title: const Text('顶栏不隐藏'),
                subtitle: const Text('开启后无论怎么滚动，顶栏都常驻（优先于上一项）'),
                trailing: Switch(
                  value: settings.keepTopBar,
                  onChanged: settings.setKeepTopBar,
                ),
                onPressed: () => settings.setKeepTopBar(!settings.keepTopBar),
              ),
            ],
          ),
          if (frostedIsAndroid) ...[
            const FrostedSectionTitle('手势'),
            FrostedSettingsGroup(
              children: [
                FrostedListRow(
                  leading: const GlyphIcon(
                    SettingsGlyphs.gestureBack,
                    size: 20,
                  ),
                  title: const Text('预测性返回手势'),
                  subtitle: const Text(
                    '滑出页面时实时预览上一页，松手才返回（兼容 Android 13+ 与国产 ROM）',
                  ),
                  trailing: Switch(
                    value: settings.predictiveBack,
                    onChanged: settings.setPredictiveBack,
                  ),
                  onPressed: () =>
                      settings.setPredictiveBack(!settings.predictiveBack),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String _tabletSummary(BuildContext context, FrostedSettings settings) {
  final tablet = context.usesNavigationRail;
  return switch (settings.tabletLayout) {
    TabletLayout.auto =>
      tablet ? '跟随屏幕 · 当前是平板形态（侧栏 + 双栏）' : '跟随屏幕 · 当前是手机形态（底栏 + 单栏）',
    TabletLayout.tablet => '已强制平板：窄屏也用侧栏，宽 ≥ 720 才开双栏',
    TabletLayout.phone => '已强制手机：平板也用底栏 + 单栏',
  };
}

Future<void> _pickTabletLayout(
  BuildContext context,
  FrostedSettings settings,
) async {
  final picked = await showFrostedChoices<TabletLayout>(
    context,
    title: '平板模式',
    choices: [
      for (final option in TabletLayout.values)
        FrostedChoice(
          value: option,
          label: option.label,
          subtitle: switch (option) {
            TabletLayout.auto => '按屏幕尺寸自动切换：短边 ≥ 600 用平板形态',
            TabletLayout.tablet => '任何屏幕都用侧栏；宽 ≥ 720 时再开双栏',
            TabletLayout.phone => '任何屏幕都用底栏 + 单栏，铺满整屏',
          },
          selected: option == settings.tabletLayout,
        ),
    ],
  );
  if (picked == null) return;
  await settings.setTabletLayout(picked);
}

Future<void> _pickM3DockLayout(
  BuildContext context,
  FrostedSettings settings,
) async {
  final picked = await showFrostedChoices<M3DockLayout>(
    context,
    title: 'M3 底栏形态',
    choices: [
      for (final layout in M3DockLayout.values)
        FrostedChoice(
          value: layout,
          label: layout.label,
          subtitle: layout == M3DockLayout.fixed
              ? '默认：76dp 通栏贴底色调毛玻璃'
              : '64dp 悬浮毛玻璃胶囊（与液态玻璃底栏等宽居中对齐）',
          selected: settings.m3DockLayout == layout,
        ),
    ],
  );
  if (picked == null) return;
  await settings.setM3DockLayout(picked);
}
