import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../dock_tab_ui.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';
import '../widgets/segmented_capsule.dart';

/// 底栏样式设置页：悬浮胶囊与贴底通栏二选一，上面给一条真实底栏做预览。
///
/// 预览不是画出来的示意图，就是主壳用的那只 [NavigationDock]：换样式、
/// 换玻璃档位、收起「动态」格，预览都会立刻跟着变，所见即所得。
class SettingsDockStylePage extends StatelessWidget {
  const SettingsDockStylePage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final isM3 = settings.isM3;
    return FrostedPage(
      title: isM3 ? 'M3 底栏样式' : '底栏样式',
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          const FrostedSectionTitle('预览'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: _DockStylePreview(settings: settings),
          ),
          if (!isM3) ...[
            const FrostedSectionTitle('样式'),
            FrostedSettingsGroup(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                  child: FrostedSegmentedControl<DockLayout>(
                    value: settings.dockLayout,
                    onChanged: settings.setDockLayout,
                    segments: const [
                      (DockLayout.floating, '悬浮式'),
                      (DockLayout.fixed, '固定式'),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Text(
                    settings.dockLayout == DockLayout.fixed
                        ? '固定式：一条通栏贴着屏幕底边，左右不留白，只有上沿是圆的；'
                              '选中格戴一层淡淡的强调色，图标与文字同时变色。'
                        : '悬浮式：一片胶囊浮在内容上方，四周留白，往下滚时能看到内容从它下面经过；'
                              '选中格会被玻璃透镜放大、着色。',
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: context.colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ] else ...[
            const FrostedSectionTitle('说明'),
            const FrostedSettingsGroup(
              children: [
                FrostedListRow(
                  leading: GlyphIcon(FrostedGlyphs.dock, size: 19),
                  title: Text('M3 统一采用贴底标准底栏'),
                  subtitle: Text(
                    '76dp 通栏贴底（含手势条安全区），选中项为 64×32dp 胶囊指示器；'
                    '切回 Prism 液态玻璃后自动恢复原有的悬浮 / 固定底栏设置。',
                  ),
                ),
              ],
            ),
          ],
          FrostedSectionTitle(isM3 ? '通用说明' : '说明'),
          const FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: GlyphIcon(FrostedGlyphs.pin, size: 19),
                title: Text('两种样式共用同一组格子'),
                subtitle: Text('顺序、图标、「动态」入口的显隐都照旧，切换样式不会换页'),
              ),
              FrostedListRow(
                leading: GlyphIcon(FrostedGlyphs.palette, size: 19),
                title: Text('玻璃效果照常生效'),
                subtitle: Text('「外观与 MD Glass」里的磨砂与折射会同时作用在两种 Prism 样式上'),
              ),
              FrostedListRow(
                leading: GlyphIcon(FrostedGlyphs.clock, size: 19),
                title: Text('滚动时是否收起底栏'),
                subtitle: Text('开关在「设置 → 使用习惯 → 滚动时自动隐藏底栏」，两种样式都适用'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 一条贴着页面底边的模拟内容 + 真实底栏，用来对比两种样式落在屏幕上的样子。
class _DockStylePreview extends StatelessWidget {
  const _DockStylePreview({required this.settings});

  final FrostedSettings settings;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final tabs = settings.visibleDockTabs;
    final destinations = [
      for (final tab in tabs)
        NavigationDockDestination(glyph: tab.glyph, label: tab.label),
    ];
    return Align(
      alignment: Alignment.center,
      child: ConstrainedBox(
        // 预览按手机宽度画：平板/横屏上拉成整页宽时，固定式会显得空荡，
        // 也不像真实底栏。手机本身比 380 窄，这里自然铺满可用宽度。
        constraints: const BoxConstraints(maxWidth: 380),
        child: SizedBox(
          height: 252,
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(context.corner(AppCorner.lg)),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(
                    color: SurfaceLevel.page.colorOf(scheme),
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _PreviewLine(width: 0.46, height: 15),
                          SizedBox(height: 10),
                          _PreviewLine(width: 0.88, height: 9),
                          SizedBox(height: 7),
                          _PreviewLine(width: 0.72, height: 9),
                          SizedBox(height: 18),
                          _PreviewTile(),
                          SizedBox(height: 12),
                          _PreviewLine(width: 0.62, height: 9),
                          SizedBox(height: 7),
                          _PreviewLine(width: 0.84, height: 9),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: MediaQuery.removePadding(
                    context: context,
                    removeBottom: true,
                    child: settings.isM3
                        ? NavigationBar(
                            destinations: [
                              for (final tab in tabs)
                                NavigationDestination(
                                  icon: const SizedBox.shrink(),
                                  glyph: tab.glyph,
                                  label: tab.label,
                                ),
                            ],
                            selectedIndex: 0,
                            onDestinationSelected: (_) {},
                          )
                        : NavigationDock(
                            style: settings.navigationDockStyle,
                            destinations: destinations,
                            selectedIndex: 0,
                            onSelected: (_) {},
                            tintSelection:
                                settings.liquidGlass != LiquidGlassLevel.off &&
                                settings.dockGlassStyle ==
                                    DockGlassPreset.crystal,
                            glassStyle: settings.navigationDockGlassStyle,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewLine extends StatelessWidget {
  const _PreviewLine({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      widthFactor: width,
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        height: height,
        decoration: ShapeDecoration(
          color: context.colorScheme.onSurface.withValues(alpha: 0.10),
          shape: const RoundedSuperellipseBorder(
            borderRadius: BorderRadius.all(Radius.circular(4)),
          ),
        ),
      ),
    );
  }
}

/// 模拟一块内容卡，让底栏的玻璃有东西可以透出来。
class _PreviewTile extends StatelessWidget {
  const _PreviewTile();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: ShapeDecoration(
            color: scheme.primary.withValues(alpha: 0.14),
            shape: const RoundedSuperellipseBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PreviewLine(width: 0.42, height: 9),
              SizedBox(height: 7),
              _PreviewLine(width: 0.7, height: 9),
            ],
          ),
        ),
      ],
    );
  }
}
