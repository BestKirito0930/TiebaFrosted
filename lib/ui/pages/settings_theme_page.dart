import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/custom_images.dart';
import '../../data/settings.dart';
import '../palette.dart';
import '../routes.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';
import '../widgets/segmented_capsule.dart';

/// 外观与 MD Glass 设置页：双设计语言直切预览 / 深浅色与 AMOLED 纯黑 / 对比度 /
/// 强调色（含 Monet、色相循环与自定义调色盘）/ 分层配色风格 / 液态玻璃（Prism 专属）/
/// 全局圆角 / 减少动效 / 字体缩放 / 重温 2.0 欢迎页。
class SettingsThemePage extends StatelessWidget {
  const SettingsThemePage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final scheme = context.colorScheme;
    final isM3 = settings.isM3;

    String accentLabel() {
      final label = accentPresetLabel(settings.accentColor);
      if (label != '自定义') return label;
      return '自定义 ${argbToHex(settings.accentColor)}';
    }

    String styleLabel(ColorStyle style) => switch (style) {
      ColorStyle.vivid => '鲜明 (Vivid)',
      ColorStyle.tinted => '微染 (Tinted)',
      ColorStyle.soft => '柔和 (Soft)',
      ColorStyle.monochrome => '单色 (Monochrome)',
      ColorStyle.expressive => '表现力 (Expressive)',
      ColorStyle.fidelity => '品牌保真 (Fidelity)',
    };

    String styleSubtitle(ColorStyle style) => switch (style) {
      ColorStyle.vivid => '高饱和强调色，色彩更加鲜明活泼',
      ColorStyle.tinted => '增强中性面主题色微染，氛围沉浸',
      ColorStyle.soft => '克制柔和色调，经典护眼耐看',
      ColorStyle.monochrome => '纯黑白灰极简单色',
      ColorStyle.expressive => 'M3 Expressive 默认：大胆互补色相搭配，层次更具张力',
      ColorStyle.fidelity => '忠实还原种子原色（贴吧蓝等品牌色）',
    };

    String glassLabel(LiquidGlassLevel level) => switch (level) {
      LiquidGlassLevel.off => '关闭',
      LiquidGlassLevel.standard => '标准',
      LiquidGlassLevel.ultra => '超高',
    };

    String backgroundSummary(FrostedSettings s) {
      if (!storedImageExists(s.backgroundImagePath)) return '未设置';
      final blur = '已设置 · 模糊 ${s.backgroundBlur}';
      if (!s.backgroundMonet) return blur;
      return s.backgroundSeed != 0 ? '$blur · Monet 取色' : '$blur · 取色中';
    }

    final availableStyles = isM3
        ? ColorStyle.values
        : const [
            ColorStyle.vivid,
            ColorStyle.tinted,
            ColorStyle.soft,
            ColorStyle.monochrome,
          ];

    return FrostedPage(
      title: '外观与 MD Glass',
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          const FrostedSectionTitle('MD Glass 界面风格'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: _UiStylePickerCard(settings: settings),
          ),
          const FrostedSectionTitle('主题模式'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FrostedCard(
              child: FrostedSegmentedControl<int>(
                value: settings.darkMode,
                onChanged: settings.setDarkMode,
                segments: const [(0, '跟随系统'), (1, '浅色'), (2, '深色')],
              ),
            ),
          ),
          const SizedBox(height: 8),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                title: const Text('AMOLED 纯黑深色'),
                subtitle: const Text('深色模式下启用纯黑背景与分层容器（双风格共享）'),
                trailing: Switch(
                  value: settings.pureBlack,
                  onChanged: settings.setPureBlack,
                ),
                onPressed: () => settings.setPureBlack(!settings.pureBlack),
              ),
              FrostedListRow(
                title: const Text('对比度档位'),
                subtitle: Text('当前：${settings.contrastLevel.label}（双风格共享）'),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () async {
                  final picked = await showFrostedChoices<M3ContrastLevel>(
                    context,
                    title: '选择对比度档位',
                    choices: [
                      for (final level in M3ContrastLevel.values)
                        FrostedChoice(
                          value: level,
                          label: level.label,
                          subtitle: switch (level) {
                            M3ContrastLevel.standard => '默认均衡对比度',
                            M3ContrastLevel.medium => '适度提高前景与背景层次差异',
                            M3ContrastLevel.high => '最大化可读性与无障碍对比度',
                          },
                          selected: settings.contrastLevel == level,
                        ),
                    ],
                  );
                  if (picked != null) await settings.setContrastLevel(picked);
                },
              ),
            ],
          ),
          const FrostedSectionTitle('色彩与材质'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                title: const Text('主题强调色'),
                subtitle: Text(accentLabel()),
                trailing: Container(
                  width: 22,
                  height: 22,
                  decoration: ShapeDecoration(
                    color: scheme.primary,
                    shape: const CircleBorder(),
                  ),
                ),
                onPressed: () async {
                  final picked = await showFrostedChoices<int>(
                    context,
                    title: '选择主题强调色',
                    choices: [
                      for (final (argb, label) in accentPresets)
                        FrostedChoice(
                          value: argb,
                          label: label,
                          selected: settings.accentColor == argb,
                          leading: Container(
                            width: 18,
                            height: 18,
                            decoration: ShapeDecoration(
                              color: Color(
                                accentArgbAt(argb, dark: context.isDark),
                              ),
                              shape: const CircleBorder(),
                            ),
                          ),
                        ),
                      for (final argb in settings.accentPalette)
                        FrostedChoice(
                          value: argb,
                          label: '自定义 ${argbToHex(argb)}',
                          selected: settings.accentColor == argb,
                          leading: Container(
                            width: 18,
                            height: 18,
                            decoration: ShapeDecoration(
                              color: Color(argb),
                              shape: const CircleBorder(),
                            ),
                          ),
                        ),
                      const FrostedChoice(
                        value: accentOpenPaletteChoice,
                        label: '打开自定义调色盘',
                        subtitle: '自己调色相 / 饱和度 / 明度，或输入十六进制',
                        leading: SizedBox(
                          width: 18,
                          height: 18,
                          child: GlyphIcon(FrostedGlyphs.palette, size: 18),
                        ),
                      ),
                    ],
                  );
                  if (!context.mounted) return;
                  if (picked == accentOpenPaletteChoice) {
                    await openSettingsPalette(context);
                    return;
                  }
                  if (picked != null) await settings.setAccentColor(picked);
                },
              ),
              FrostedListRow(
                leading: const GlyphIcon(FrostedGlyphs.palette, size: 19),
                title: const Text('自定义调色盘'),
                subtitle: Text(
                  settings.accentPalette.isEmpty
                      ? '自己调任意强调色，收藏成常用色板'
                      : '已收藏 ${settings.accentPalette.length} 色 · 点按即可换回',
                ),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () => openSettingsPalette(context),
              ),
              FrostedListRow(
                leading: const GlyphIcon(FrostedGlyphs.image, size: 19),
                title: const Text('自定义背景'),
                subtitle: Text(backgroundSummary(settings)),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () => openBackgroundSettings(context),
              ),
              FrostedListRow(
                title: Text(isM3 ? '配色风格（M3 独立存档）' : '配色风格（Prism 独立存档）'),
                subtitle: Text(styleLabel(settings.activeColorStyle)),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () async {
                  final picked = await showFrostedChoices<ColorStyle>(
                    context,
                    title: '配色风格',
                    choices: [
                      for (final style in availableStyles)
                        FrostedChoice(
                          value: style,
                          label: styleLabel(style),
                          subtitle: styleSubtitle(style),
                          selected: settings.activeColorStyle == style,
                        ),
                    ],
                  );
                  if (picked != null) await settings.setActiveColorStyle(picked);
                },
              ),
              if (isM3)
                const FrostedListRow(
                  title: Text('液态玻璃参数已保留'),
                  subtitle: Text('仅在 Prism 液态玻璃风格下生效，切回 Prism 时自动无损恢复'),
                )
              else ...[
                FrostedListRow(
                  title: const Text('液态玻璃'),
                  subtitle: Text(
                    '当前档位：${glassLabel(settings.liquidGlass)}（顶栏与底栏共用）',
                  ),
                  trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                  onPressed: () async {
                    final picked = await showFrostedChoices<LiquidGlassLevel>(
                      context,
                      title: '液态玻璃档位',
                      choices:
                          const [
                                FrostedChoice(
                                  value: LiquidGlassLevel.off,
                                  label: '关闭',
                                  subtitle: '最低开销，适合低端设备',
                                ),
                                FrostedChoice(
                                  value: LiquidGlassLevel.standard,
                                  label: '标准（推荐）',
                                  subtitle: '兼顾液态玻璃质感与流畅帧率',
                                ),
                                FrostedChoice(
                                  value: LiquidGlassLevel.ultra,
                                  label: '超高',
                                  subtitle: '完整实时折射与层次模糊细节',
                                ),
                              ]
                              .map(
                                (c) => FrostedChoice(
                                  value: c.value,
                                  label: c.label,
                                  subtitle: c.subtitle,
                                  selected: settings.liquidGlass == c.value,
                                ),
                              )
                              .toList(),
                    );
                    if (picked != null) await settings.setLiquidGlass(picked);
                  },
                ),
                FrostedListRow(
                  title: const Text('液态玻璃样式'),
                  subtitle: Text(
                    '${dockGlassSummary(glassEnabled: settings.liquidGlass != LiquidGlassLevel.off, style: settings.dockGlassStyle, frost: settings.dockFrostAmount, refraction: settings.dockRefractionAmount)} · 顶栏与底栏同步',
                  ),
                  trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                  onPressed: () => openDockGlassSettings(context),
                ),
                FrostedListRow(
                  title: const Text('顶栏毛玻璃模糊'),
                  subtitle: const Text('顶栏与底部输入栏背景实时模糊'),
                  trailing: Switch(
                    value: settings.blurEffects,
                    onChanged: settings.setBlurEffects,
                  ),
                  onPressed: () =>
                      settings.setBlurEffects(!settings.blurEffects),
                ),
                FrostedListRow(
                  title: const Text('顶栏玻璃描边'),
                  subtitle: const Text('暗色模式下顶栏下沿的一圈亮边；关掉更干净，底栏胶囊不受影响'),
                  trailing: Switch(
                    value: settings.topBarGlassEdge,
                    onChanged: settings.setTopBarGlassEdge,
                  ),
                  onPressed: () =>
                      settings.setTopBarGlassEdge(!settings.topBarGlassEdge),
                ),
              ],
            ],
          ),
          const FrostedSectionTitle('界面形状'),
          FrostedSettingsGroup(
            children: [_CornerRadiusControl(settings: settings)],
          ),
          const FrostedSectionTitle('动效'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                title: const Text('减少界面动效'),
                subtitle: const Text(
                  '页面转场、底栏弹簧、刷新、横幅与液态玻璃过渡改为即时切换；'
                  '系统「移除动画」开启时同样生效',
                ),
                trailing: Switch(
                  value: settings.reduceMotion,
                  onChanged: settings.setReduceMotion,
                ),
                onPressed: () =>
                    settings.setReduceMotion(!settings.reduceMotion),
              ),
            ],
          ),
          const FrostedSectionTitle('排版与字号'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(FrostedGlyphs.sort, size: 19),
                title: const Text('字体与字号'),
                subtitle: const Text('标题 / 楼主名 / 正文 / 回复 / 楼中楼 分类调节，含预览'),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () => openSettingsFont(context),
              ),
            ],
          ),
          const FrostedSectionTitle('2.0 指南'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(Glyphs.sparkles, size: 19),
                title: const Text('重温 2.0 欢迎页与使用指南'),
                subtitle: const Text('重新体验 MD Glass 双风格实时对比与效率小贴士'),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () => openV2Onboarding(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UiStylePickerCard extends StatelessWidget {
  const _UiStylePickerCard({required this.settings});

  final FrostedSettings settings;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return FrostedCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _StyleOptionTile(
                  selected: settings.uiStyle == UiStyle.prism,
                  title: 'Prism 液态玻璃',
                  subtitle: '默认 · 磨砂折射',
                  icon: Glyphs.palette,
                  onTap: () => settings.setUiStyle(UiStyle.prism),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StyleOptionTile(
                  selected: settings.uiStyle == UiStyle.material3,
                  title: 'M3 Expressive',
                  subtitle: '2.0 新增 · 动态色阶',
                  icon: Glyphs.sparkles,
                  onTap: () => settings.setUiStyle(UiStyle.material3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '配色方案按风格独立存档，来回切换互不串味，全部液态玻璃参数无损保留。',
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _StyleOptionTile extends StatelessWidget {
  const _StyleOptionTile({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final Glyph icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final bg = selected ? scheme.primaryContainer : scheme.surfaceContainerHigh;
    final fg = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    final subFg = selected
        ? scheme.onPrimaryContainer.withValues(alpha: 0.8)
        : scheme.onSurfaceVariant;
    final shape = styleShape(
      context,
      context.isM3 ? M3Corner.md : AppCorner.md,
      side: selected
          ? BorderSide(color: scheme.primary, width: 1.5)
          : BorderSide.none,
    );
    return PressRegion(
      onTap: onTap,
      shape: shape,
      fill: bg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GlyphIcon(icon, size: 17, color: selected ? scheme.primary : fg),
                const Spacer(),
                if (selected)
                  GlyphIcon(Glyphs.check, size: 16, color: scheme.primary),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.footnote
                  .of(context, emphasized: true)
                  .copyWith(color: fg),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption2.of(context).copyWith(color: subFg),
            ),
          ],
        ),
      ),
    );
  }
}

/// 界面圆角滑杆：0% = 直角，100% = 设计默认，150% = 更圆。
class _CornerRadiusControl extends StatelessWidget {
  const _CornerRadiusControl({required this.settings});

  final FrostedSettings settings;

  @override
  Widget build(BuildContext context) {
    final percent = (settings.cornerScale * 100).round();
    final caption = AppTextStyle.caption1
        .of(context)
        .copyWith(color: context.colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '界面圆角',
                style: AppTextStyle.body
                    .of(context)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                percent == 0 ? '直角' : '$percent%',
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(
                      color: context.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Slider(
            value: settings.cornerScale,
            min: AppCorners.minScale,
            max: AppCorners.maxScale,
            divisions: 30,
            label: percent == 0 ? '直角' : '$percent%',
            onChanged: settings.setCornerScale,
          ),
          Row(
            children: [
              Text('直角', style: caption),
              const Spacer(),
              Text('默认', style: caption),
              const Spacer(),
              Text('更圆', style: caption),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '卡片、弹窗、面板、按钮、输入框、标签与固定底栏上沿一起缩放；'
            '头像、开关、进度这类圆形部件保持原样。',
            style: caption,
          ),
        ],
      ),
    );
  }
}
