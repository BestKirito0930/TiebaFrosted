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

/// 外观设置页：深浅色 / 强调色（含 Monet、色相循环与自定义调色盘）/ 4 档 ColorStyle / 3 档液态玻璃 / 字体缩放。
class SettingsThemePage extends StatelessWidget {
  const SettingsThemePage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final scheme = context.colorScheme;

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
    };

    String styleSubtitle(ColorStyle style) => switch (style) {
      ColorStyle.vivid => '高饱和强调色，界面底色保持中性',
      ColorStyle.tinted => '高饱和强调色，卡片与页面带主题色微染',
      ColorStyle.soft => '克制柔和色调，护眼耐看',
      ColorStyle.monochrome => '纯黑白灰极简单色',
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

    return FrostedPage(
      title: '外观与液态玻璃',
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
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
                    shape: AppShape.full,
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
                              shape: AppShape.full,
                            ),
                          ),
                        ),
                      // 收藏过的自定义颜色直接列在这里：调色盘是候选池，
                      // 常用的几个不该每次都要跳页去挑。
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
                              shape: AppShape.full,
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
                title: const Text('配色风格 (ColorStyle)'),
                subtitle: Text(styleLabel(settings.colorStyle)),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () async {
                  final picked = await showFrostedChoices<ColorStyle>(
                    context,
                    title: '配色风格',
                    choices: [
                      for (final style in ColorStyle.values)
                        FrostedChoice(
                          value: style,
                          label: styleLabel(style),
                          subtitle: styleSubtitle(style),
                          selected: settings.colorStyle == style,
                        ),
                    ],
                  );
                  if (picked != null) await settings.setColorStyle(picked);
                },
              ),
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
                onPressed: () => settings.setBlurEffects(!settings.blurEffects),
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
        ],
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
