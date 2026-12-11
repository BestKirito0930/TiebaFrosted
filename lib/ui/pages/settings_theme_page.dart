import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../routes.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';
import '../widgets/segmented_capsule.dart';

/// 外观设置页：深浅色 / 强调色（含 Monet 与色相循环）/ 4 档 ColorStyle / 3 档液态玻璃 / 字体缩放。
class SettingsThemePage extends StatelessWidget {
  const SettingsThemePage({super.key});

  static const _accentPresets = <(int, String)>[
    (0, '跟随壁纸 (Monet) / 贴吧蓝'),
    (0xFF4E9EF5, '贴吧蓝'),
    (0xFF0A84FF, '海蓝'),
    (0xFF30D158, '翠绿'),
    (0xFFFF9F0A, '琥珀'),
    (0xFFFF375F, '玫红'),
    (0xFFBF5AF2, '紫罗兰'),
    (accentHueCycle, '色相循环'),
  ];

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final scheme = context.colorScheme;

    String accentLabel() {
      for (final (v, label) in _accentPresets) {
        if (v == settings.accentColor) return label;
      }
      return '自定义';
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
                      for (final (argb, label) in _accentPresets)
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
                    ],
                  );
                  if (picked != null) await settings.setAccentColor(picked);
                },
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
