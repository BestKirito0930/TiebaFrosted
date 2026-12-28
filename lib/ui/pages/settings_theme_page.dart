import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/platform.dart';
import '../../data/native_channels.dart';
import '../../data/settings.dart';
import '../palette.dart';
import '../routes.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';
import '../widgets/segmented_capsule.dart';

/// 主题与外观设置页：双设计语言切换 / 深浅色与 AMOLED 纯黑 / 对比度 /
/// 强调色（含 Monet、色相循环与自定义调色盘）/ 分层配色风格 / 液态玻璃（Prism 专属）/
/// 全局圆角 / 减少动效 / 桌面图标。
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

    final availableStyles = isM3
        ? ColorStyle.values
        : const [
            ColorStyle.vivid,
            ColorStyle.tinted,
            ColorStyle.soft,
            ColorStyle.monochrome,
          ];

    return FrostedPage(
      title: '主题与外观',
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
                leading: const GlyphIcon(SettingsGlyphs.darkMode, size: 20),
                title: const Text('AMOLED 纯黑深色'),
                subtitle: const Text('深色模式下启用纯黑背景与分层容器（双风格共享）'),
                trailing: Switch(
                  value: settings.pureBlack,
                  onChanged: settings.setPureBlack,
                ),
                onPressed: () => settings.setPureBlack(!settings.pureBlack),
              ),
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.contrast, size: 20),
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
                leading: const GlyphIcon(SettingsGlyphs.colorSwatch, size: 20),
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
                leading: const GlyphIcon(SettingsGlyphs.colorSwatch, size: 20),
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
                leading: const GlyphIcon(SettingsGlyphs.colorSwatch, size: 20),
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
                  if (picked != null) {
                    await settings.setActiveColorStyle(picked);
                  }
                },
              ),
              if (!isM3) ...[
                FrostedListRow(
                  leading: const GlyphIcon(SettingsGlyphs.glass, size: 20),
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
                  leading: const GlyphIcon(SettingsGlyphs.glass, size: 20),
                  title: const Text('液态玻璃样式'),
                  subtitle: Text(
                    '${dockGlassSummary(glassEnabled: settings.liquidGlass != LiquidGlassLevel.off, style: settings.dockGlassStyle, frost: settings.dockFrostAmount, refraction: settings.dockRefractionAmount)} · 顶栏与底栏同步',
                  ),
                  trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                  onPressed: () => openDockGlassSettings(context),
                ),
                FrostedListRow(
                  leading: const GlyphIcon(SettingsGlyphs.glass, size: 20),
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
                  leading: const GlyphIcon(SettingsGlyphs.glass, size: 20),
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
          if (isM3) ...[
            const FrostedSectionTitle('M3 毛玻璃透明'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: _M3GlassPreviewCard(settings: settings),
            ),
            const SizedBox(height: 8),
            FrostedSettingsGroup(
              children: [_M3GlassControls(settings: settings)],
            ),
          ],
          const FrostedSectionTitle('界面形状'),
          FrostedSettingsGroup(
            children: [_CornerRadiusControl(settings: settings)],
          ),
          const FrostedSectionTitle('动效'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.motion, size: 20),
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
          if (frostedIsAndroid) ...[
            const FrostedSectionTitle('桌面图标'),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: _AppIconPickerCard(),
            ),
          ],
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
                  subtitle: '2.0 · 色调毛玻璃',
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
                GlyphIcon(
                  icon,
                  size: 17,
                  color: selected ? scheme.primary : fg,
                ),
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

class _AppIconPickerCard extends StatefulWidget {
  const _AppIconPickerCard();

  @override
  State<_AppIconPickerCard> createState() => _AppIconPickerCardState();
}

class _AppIconPickerCardState extends State<_AppIconPickerCard> {
  AppIconVariant _current = AppIconVariant.liquidBlue;
  bool _switching = false;

  @override
  void initState() {
    super.initState();
    NativeChannels.getAppIcon().then((key) {
      if (!mounted) return;
      setState(() => _current = AppIconVariant.fromKey(key));
    });
  }

  Future<void> _select(AppIconVariant variant) async {
    if (_switching || variant == _current) return;
    setState(() => _switching = true);
    final ok = await NativeChannels.setAppIcon(variant.key);
    if (!mounted) return;
    setState(() {
      _switching = false;
      if (ok) _current = variant;
    });
    showFrostedToast(
      context,
      ok ? '已切换为「${variant.label}」，桌面可能需要数秒刷新' : '切换桌面图标失败',
      level: ok ? BannerLevel.info : BannerLevel.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return FrostedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final variant in AppIconVariant.values) ...[
                if (variant != AppIconVariant.values.first)
                  const SizedBox(width: 8),
                Expanded(
                  child: _IconTile(
                    variant: variant,
                    selected: variant == _current,
                    onTap: () => _select(variant),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _current.description,
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.variant,
    required this.selected,
    required this.onTap,
  });

  final AppIconVariant variant;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final (Color bg, Color fg) = switch (variant) {
      AppIconVariant.liquidBlue => (
        const Color(0xFF2F88F0),
        const Color(0xFFFFFFFF),
      ),
      AppIconVariant.white => (
        const Color(0xFFFFFFFF),
        const Color(0xFF2F88F0),
      ),
      AppIconVariant.dark => (const Color(0xFF000000), const Color(0xFFE8F2FF)),
      AppIconVariant.mono => (const Color(0xFFE6EAF0), const Color(0xFF181C22)),
    };
    return FrostedTapSurface(
      onPressed: onTap,
      radius: context.corner(AppCorner.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(context.corner(AppCorner.sm)),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Center(
                child: Text(
                  '贴',
                  style: TextStyle(
                    color: fg,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              variant.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption2
                  .of(context)
                  .copyWith(
                    color: selected ? scheme.primary : scheme.onSurface,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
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

/// M3 色调毛玻璃实时预览沙盒（彩晕背景 + 磨砂顶栏 + 样板卡片 + 当前形态毛玻璃底栏）。
class _M3GlassPreviewCard extends StatelessWidget {
  const _M3GlassPreviewCard({required this.settings});

  final FrostedSettings settings;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final glassOn = settings.m3GlassMode != M3GlassMode.off;
    final opacityPct = (settings.m3GlassOpacity * 100).round();
    final blurPct = (settings.m3GlassBlur * 100).round();
    final barRadius = settings.m3DockLayout == M3DockLayout.floating
        ? BorderRadius.circular(M3Corner.full)
        : BorderRadius.zero;
    return ClipRRect(
      borderRadius: BorderRadius.circular(context.corner(M3Corner.xl)),
      child: Stack(
        children: [
          const Positioned.fill(child: M3GlassPreviewBackdrop()),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              M3GlassSurface(
                tier: M3GlassTier.chrome,
                baseAlpha: 0.74,
                baseSigma: 16.0,
                borderEdges: M3GlassBorderEdges.bottom,
                grouped: false,
                enableSheen: false,
                animate: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      GlyphIcon(
                        Glyphs.sparkles,
                        size: 16,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'MD3 毛玻璃 · ${settings.m3GlassMode.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.footnote
                              .of(context, emphasized: true)
                              .copyWith(color: scheme.onSurface),
                        ),
                      ),
                      Text(
                        glassOn ? '$opacityPct% · 模糊 $blurPct%' : '纯色实底',
                        style: AppTextStyle.caption1
                            .of(context, emphasized: true)
                            .copyWith(color: scheme.primary),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: ShapeDecoration(
                        color: scheme.surfaceContainerLow.withValues(
                          alpha: glassOn
                              ? settings.m3GlassOpacity.clamp(0.45, 0.98)
                              : 1.0,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(M3Corner.md),
                          side: m3ReadingBorderSide(context),
                        ),
                      ),
                      child: Text(
                        '拖动下方滑杆可即时观察锐利色带在顶栏、底栏后的模糊与通透变化；信息流卡片不挂模糊，滑动保持轻快。',
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: scheme.onSurface),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: M3GlassSurface(
                        tier: M3GlassTier.chrome,
                        fullOnly: true,
                        baseAlpha: 0.72,
                        baseSigma: 16.0,
                        borderRadius: BorderRadius.circular(M3Corner.full),
                        borderEdges: M3GlassBorderEdges.all,
                        grouped: false,
                        enableSheen: false,
                        animate: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          child: Text(
                            settings.m3GlassMode == M3GlassMode.full
                                ? '沉浸模式 · 搜索/头卡毛玻璃已开启'
                                : '轻雾/关闭 · 辅助胶囊保持不模糊',
                            style: AppTextStyle.caption2
                                .of(context, emphasized: true)
                                .copyWith(color: scheme.onSurface),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: settings.m3DockLayout == M3DockLayout.floating
                    ? const EdgeInsets.fromLTRB(16, 0, 16, 12)
                    : EdgeInsets.zero,
                child: M3GlassSurface(
                  tier: M3GlassTier.chrome,
                  baseAlpha: settings.m3DockLayout == M3DockLayout.floating
                      ? 0.72
                      : 0.76,
                  baseSigma: settings.m3DockLayout == M3DockLayout.floating
                      ? 20.0
                      : 18.0,
                  borderRadius: barRadius,
                  borderEdges: settings.m3DockLayout == M3DockLayout.floating
                      ? M3GlassBorderEdges.all
                      : M3GlassBorderEdges.top,
                  grouped: false,
                  enableSheen: settings.m3DockLayout == M3DockLayout.floating,
                  animate: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        for (final (i, label) in const [
                          '首页',
                          '动态',
                          '消息',
                          '我的',
                        ].indexed)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: ShapeDecoration(
                              color: i == 0
                                  ? scheme.secondaryContainer.withValues(
                                      alpha: 0.90,
                                    )
                                  : const Color(0x00000000),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  M3Corner.full,
                                ),
                              ),
                            ),
                            child: Text(
                              label,
                              style: AppTextStyle.caption2
                                  .of(context, emphasized: i == 0)
                                  .copyWith(
                                    color: i == 0
                                        ? scheme.onSecondaryContainer
                                        : scheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _M3GlassControls extends StatelessWidget {
  const _M3GlassControls({required this.settings});

  final FrostedSettings settings;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final caption = AppTextStyle.caption1
        .of(context)
        .copyWith(color: scheme.onSurfaceVariant);
    final config = settings.m3GlassConfig;
    final opacityPct = (settings.m3GlassOpacity * 100).round();
    final blurPct = (settings.m3GlassBlur * 100).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FrostedSegmentedControl<M3GlassMode>(
            value: settings.m3GlassMode,
            onChanged: settings.setM3GlassMode,
            segments: const [
              (M3GlassMode.off, '关闭'),
              (M3GlassMode.subtle, '轻雾通透'),
              (M3GlassMode.full, '沉浸毛玻璃'),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('一键预设', style: caption),
              for (final preset in M3GlassPreset.values)
                FilterChip(
                  label: preset.label,
                  selected: preset.matches(config),
                  onSelected: (_) => settings.applyM3GlassPreset(preset),
                ),
            ],
          ),
          if (settings.m3GlassMode != M3GlassMode.off) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  '表面不透明度',
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Text(
                  '$opacityPct%',
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
            Slider(
              value: settings.m3GlassOpacity,
              min: M3GlassConfig.minOpacity,
              max: M3GlassConfig.maxOpacity,
              divisions: 55,
              label: '$opacityPct%',
              onChanged: settings.setM3GlassOpacity,
            ),
            if (settings.m3GlassOpacity < 0.62)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '极低透明度在复杂背景图下可能降低文字清晰度',
                  style: caption.copyWith(color: scheme.error),
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  '磨砂模糊度',
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Text(
                  '$blurPct%',
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
            Slider(
              value: settings.m3GlassBlur,
              min: M3GlassConfig.minBlurScale,
              max: M3GlassConfig.maxBlurScale,
              divisions: 15,
              label: '$blurPct%',
              onChanged: settings.setM3GlassBlur,
            ),
            Text('仅作用于顶栏、底栏、弹窗与弹层；滚动列表卡片永不挂独立模糊。', style: caption),
          ],
        ],
      ),
    );
  }
}
