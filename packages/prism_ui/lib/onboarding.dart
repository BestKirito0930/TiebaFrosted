import 'package:flutter/widgets.dart';
import 'package:prism_ui/chip.dart';
import 'package:prism_ui/color.dart';
import 'package:prism_ui/common_button.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/fade_through.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/motion.dart';
import 'package:prism_ui/navigation_bar.dart' as m3_nav;
import 'package:prism_ui/navigation_dock.dart';
import 'package:prism_ui/press_region.dart';
import 'package:prism_ui/segmented_control.dart';
import 'package:prism_ui/shape.dart';
import 'package:prism_ui/surface.dart';
import 'package:prism_ui/switch.dart';
import 'package:prism_ui/theme_cross_fade.dart';
import 'package:prism_ui/theme_data.dart';
import 'package:prism_ui/typography.dart';
import 'package:prism_ui/ui_style.dart';

/// 第 1 屏的亮点摘要条。
class OnboardingHighlight {
  const OnboardingHighlight({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final Glyph icon;
  final String title;
  final String subtitle;
}

/// 第 4 屏的精炼图文效率卡。
class OnboardingTipCard {
  const OnboardingTipCard({
    required this.icon,
    required this.title,
    required this.description,
  });

  final Glyph icon;
  final String title;
  final String description;
}

/// 第 3 屏的主题强调色预设项。
class OnboardingAccentOption {
  const OnboardingAccentOption({
    required this.value,
    required this.label,
    required this.color,
    this.isCycle = false,
  });

  final int value;
  final String label;
  final Color color;
  final bool isCycle;
}

/// MD Glass 2.0 全员统一 4 屏欢迎页与首次使用指南公共骨架。
///
/// - 手机竖屏（`< 720dp`）：上下单栏，内容区支持小屏纵向滚动防溢出；
/// - 平板 / Windows 宽屏（`>= 720dp`）：左右双栏居中卡片（左区步骤标题与选项，
///   右区固定大尺寸实时交互沙盒）。
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({
    super.key,
    required this.appName,
    required this.appIcon,
    required this.currentStyle,
    required this.onStyleChanged,
    required this.darkMode,
    required this.onDarkModeChanged,
    required this.pureBlack,
    required this.onPureBlackChanged,
    required this.accentColor,
    required this.accentOptions,
    required this.onAccentChanged,
    required this.colorStyle,
    required this.colorStyleOptions,
    required this.onColorStyleChanged,
    required this.isLoggedIn,
    required this.sampleCardBuilder,
    required this.previewDestinations,
    required this.highlights,
    required this.tips,
    required this.onSkip,
    required this.onFinish,
    this.onLoginFirst,
  });

  final String appName;
  final Widget appIcon;

  final UiStyle currentStyle;
  final ValueChanged<UiStyle> onStyleChanged;

  final int darkMode; // 0 system, 1 light, 2 dark
  final ValueChanged<int> onDarkModeChanged;

  final bool pureBlack;
  final ValueChanged<bool> onPureBlackChanged;

  final int accentColor;
  final List<OnboardingAccentOption> accentOptions;
  final ValueChanged<int> onAccentChanged;

  final ColorStyle colorStyle;
  final List<(ColorStyle style, String label)> colorStyleOptions;
  final ValueChanged<ColorStyle> onColorStyleChanged;

  final bool isLoggedIn;
  final WidgetBuilder sampleCardBuilder;
  final List<NavigationDockDestination> previewDestinations;
  final List<OnboardingHighlight> highlights;
  final List<OnboardingTipCard> tips;

  final VoidCallback onSkip;
  final VoidCallback onFinish;
  final VoidCallback? onLoginFirst;

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  int _step = 0;
  bool _sandboxSwitch = true;
  bool _sandboxFilter = true;

  static const _totalSteps = 4;

  void _next() {
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
    } else {
      widget.onFinish();
    }
  }

  void _prev() {
    if (_step > 0) {
      setState(() => _step--);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final bg = SurfaceLevel.page.colorIn(context);
    final wide = MediaQuery.sizeOf(context).width >= 720;

    return ThemeCrossFade(
      enabled: !context.disableAnimations,
      child: Surface(
        color: bg,
        child: SafeArea(
          child: Column(
            children: [
              // 顶栏：Expressive 进度胶囊点 + 跳过
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 16, 4),
                child: Row(
                  children: [
                    _StepDots(current: _step, count: _totalSteps),
                    const Spacer(),
                    TextButton(
                      onPressed: widget.onSkip,
                      child: const Text('跳过'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: wide ? 1040 : 560,
                    ),
                    child: AnimatedSwitcher(
                      duration: context.motionDuration(
                        M3Motion.fadeThroughDuration,
                      ),
                      transitionBuilder: (child, animation) =>
                          FadeThroughTransition(
                            animation: animation,
                            secondaryAnimation: kAlwaysDismissedAnimation,
                            child: child,
                          ),
                      child: KeyedSubtree(
                        key: ValueKey('onboarding-step-$_step'),
                        child: wide
                            ? _buildWideStep(context, scheme)
                            : _buildCompactStep(context, scheme),
                      ),
                    ),
                  ),
                ),
              ),
              // 底部导航操作栏
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 1040 : 560),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          if (_step > 0) ...[
                            TextButton(
                              onPressed: _prev,
                              child: const Text('上一步'),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: FilledButton(
                                onPressed: _next,
                                child: Text(
                                  switch (_step) {
                                    0 => '开始探索 2.0',
                                    3 => '进入 ${widget.appName} 2.0',
                                    _ => '下一步',
                                  },
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_step == _totalSteps - 1 &&
                          !widget.isLoggedIn &&
                          widget.onLoginFirst != null) ...[
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: widget.onLoginFirst,
                          child: const Text('先登录账号再进入'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactStep(BuildContext context, ColorScheme scheme) {
    final content = switch (_step) {
      0 => _WelcomeHeroStep(
        appName: widget.appName,
        appIcon: widget.appIcon,
        highlights: widget.highlights,
      ),
      1 => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSandbox(context, compact: true),
          const SizedBox(height: 16),
          _StylePickStep(
            currentStyle: widget.currentStyle,
            onChanged: widget.onStyleChanged,
          ),
        ],
      ),
      2 => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSandbox(context, compact: true),
          const SizedBox(height: 16),
          _PersonalizeStep(
            darkMode: widget.darkMode,
            onDarkModeChanged: widget.onDarkModeChanged,
            pureBlack: widget.pureBlack,
            onPureBlackChanged: widget.onPureBlackChanged,
            accentColor: widget.accentColor,
            accentOptions: widget.accentOptions,
            onAccentChanged: widget.onAccentChanged,
            colorStyle: widget.colorStyle,
            colorStyleOptions: widget.colorStyleOptions,
            onColorStyleChanged: widget.onColorStyleChanged,
          ),
        ],
      ),
      _ => _TipsStep(tips: widget.tips),
    };
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: content,
    );
  }

  Widget _buildWideStep(BuildContext context, ColorScheme scheme) {
    if (_step == 0) {
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
        child: _WelcomeHeroStep(
          appName: widget.appName,
          appIcon: widget.appIcon,
          highlights: widget.highlights,
          wide: true,
        ),
      );
    }
    if (_step == 3) {
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
        child: _TipsStep(tips: widget.tips, wide: true),
      );
    }
    final controls = _step == 1
        ? _StylePickStep(
            currentStyle: widget.currentStyle,
            onChanged: widget.onStyleChanged,
          )
        : _PersonalizeStep(
            darkMode: widget.darkMode,
            onDarkModeChanged: widget.onDarkModeChanged,
            pureBlack: widget.pureBlack,
            onPureBlackChanged: widget.onPureBlackChanged,
            accentColor: widget.accentColor,
            accentOptions: widget.accentOptions,
            onAccentChanged: widget.onAccentChanged,
            colorStyle: widget.colorStyle,
            colorStyleOptions: widget.colorStyleOptions,
            onColorStyleChanged: widget.onColorStyleChanged,
          );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 5,
            child: SingleChildScrollView(child: controls),
          ),
          const SizedBox(width: 28),
          Expanded(
            flex: 6,
            child: SingleChildScrollView(
              child: _buildSandbox(context, compact: false),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSandbox(BuildContext context, {required bool compact}) {
    final scheme = context.colorScheme;
    final isM3 = widget.currentStyle == UiStyle.material3;
    final radius = isM3 ? M3Corner.xl : AppCorner.lg;
    final bg = SurfaceLevel.page.colorOf(scheme, m3: isM3);
    final barBg = isM3
        ? scheme.surfaceContainer
        : SurfaceLevel.floatingOf(scheme).colorOf(scheme);

    return Container(
      decoration: ShapeDecoration(
        color: bg,
        shape: styleShape(
          context,
          radius,
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.45)),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 微缩顶栏
          Container(
            height: isM3 ? 44 : 46,
            color: barBg,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Text(
                  isM3 ? 'Material 3 Expressive' : 'Prism 液态玻璃',
                  style: AppTextStyle.callout
                      .of(context, emphasized: true)
                      .copyWith(color: scheme.onSurface),
                ),
                const Spacer(),
                GlyphIcon(
                  isM3 ? Glyphs.sparkles : Glyphs.palette,
                  size: 16,
                  color: scheme.primary,
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.all(compact ? 12 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                widget.sampleCardBuilder(context),
                SizedBox(height: compact ? 10 : 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilterChip(
                      label: '实时预览',
                      selected: _sandboxFilter,
                      onSelected: (v) => setState(() => _sandboxFilter = v),
                    ),
                    Switch(
                      value: _sandboxSwitch,
                      onChanged: (v) => setState(() => _sandboxSwitch = v),
                    ),
                    FilledTonalButton(
                      onPressed: () =>
                          setState(() => _sandboxSwitch = !_sandboxSwitch),
                      child: const Text('点按体验'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // 底部真实导航预览
          MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            removeTop: true,
            child: isM3
                ? m3_nav.NavigationBar(
                    destinations: [
                      for (final d in widget.previewDestinations)
                        m3_nav.NavigationDestination(
                          icon: d.icon ?? const SizedBox.shrink(),
                          glyph: d.icon == null ? d.glyph : null,
                          label: d.label,
                        ),
                    ],
                    selectedIndex: 0,
                    onDestinationSelected: (_) {},
                  )
                : NavigationDock(
                    destinations: widget.previewDestinations,
                    selectedIndex: 0,
                    onSelected: (_) {},
                    style: NavigationDockStyle.floating,
                  ),
          ),
        ],
      ),
    );
  }
}

class _StepDots extends StatelessWidget {
  const _StepDots({required this.current, required this.count});

  final int current;
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final duration = context.motionDuration(M3Motion.fastSpatialDuration);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            width: i == current ? 24 : 8,
            height: 8,
            decoration: ShapeDecoration(
              color: i == current
                  ? scheme.primary
                  : scheme.outlineVariant.withValues(alpha: 0.7),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(M3Corner.full),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WelcomeHeroStep extends StatelessWidget {
  const _WelcomeHeroStep({
    required this.appName,
    required this.appIcon,
    required this.highlights,
    this.wide = false,
  });

  final String appName;
  final Widget appIcon;
  final List<OnboardingHighlight> highlights;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final hero = Column(
      children: [
        Container(
          width: 96,
          height: 96,
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            shape: const CircleBorder(),
            gradient: RadialGradient(
              colors: [
                scheme.primaryContainer.withValues(alpha: 0.85),
                scheme.tertiaryContainer.withValues(alpha: 0.25),
                Colors.transparent,
              ],
            ),
          ),
          child: appIcon,
        ),
        const SizedBox(height: 16),
        Text(
          '欢迎来到 $appName 2.0',
          textAlign: TextAlign.center,
          style: AppTextStyle.title1
              .of(context, emphasized: true)
              .copyWith(color: scheme.onSurface),
        ),
        const SizedBox(height: 8),
        Text(
          'MD Glass 设计体系：经典 Prism 液态玻璃 × 全新 Material 3 Expressive',
          textAlign: TextAlign.center,
          style: AppTextStyle.subheadline
              .of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );

    final cards = [
      for (final h in highlights)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: ShapeDecoration(
            color: context.isM3
                ? scheme.surfaceContainer
                : SurfaceLevel.card.colorOf(scheme),
            shape: styleShape(context, context.isM3 ? M3Corner.lg : AppCorner.lg),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: scheme.secondaryContainer,
                  shape: const CircleBorder(),
                ),
                child: GlyphIcon(
                  h.icon,
                  size: 18,
                  color: scheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      h.title,
                      style: AppTextStyle.headline
                          .of(context, emphasized: true)
                          .copyWith(color: scheme.onSurface),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      h.subtitle,
                      style: AppTextStyle.subheadline
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: wide ? 12 : 8),
        hero,
        const SizedBox(height: 24),
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          cards[i],
        ],
      ],
    );
  }
}

class _StylePickStep extends StatelessWidget {
  const _StylePickStep({
    required this.currentStyle,
    required this.onChanged,
  });

  final UiStyle currentStyle;
  final ValueChanged<UiStyle> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '选择你喜欢的设计语言',
          style: AppTextStyle.title2
              .of(context, emphasized: true)
              .copyWith(color: scheme.onSurface),
        ),
        const SizedBox(height: 6),
        Text(
          '两套风格各自记住配色与底栏偏好，随时可在设置中一秒互切。',
          style: AppTextStyle.subheadline
              .of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 14),
        _StyleChoiceCard(
          selected: currentStyle == UiStyle.prism,
          title: 'Prism 液态玻璃',
          badge: '默认',
          subtitle: '悬浮液态折射底栏 · 顶栏毛玻璃 · 超椭圆曲线',
          icon: Glyphs.palette,
          onTap: () => onChanged(UiStyle.prism),
        ),
        const SizedBox(height: 10),
        _StyleChoiceCard(
          selected: currentStyle == UiStyle.material3,
          title: 'Material 3 Expressive',
          badge: '2.0 新增',
          subtitle: 'Expressive 悬浮底栏 · 分段圆角卡片 · 动态色阶与水波纹 · 更省电',
          icon: Glyphs.sparkles,
          onTap: () => onChanged(UiStyle.material3),
        ),
      ],
    );
  }
}

class _StyleChoiceCard extends StatelessWidget {
  const _StyleChoiceCard({
    required this.selected,
    required this.title,
    required this.badge,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String badge;
  final String subtitle;
  final Glyph icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final bg = selected
        ? scheme.primaryContainer
        : (context.isM3
              ? scheme.surfaceContainer
              : SurfaceLevel.card.colorOf(scheme));
    final fg = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    final subFg = selected
        ? scheme.onPrimaryContainer.withValues(alpha: 0.8)
        : scheme.onSurfaceVariant;
    final shape = styleShape(
      context,
      context.isM3 ? M3Corner.lg : AppCorner.lg,
      side: selected
          ? BorderSide(color: scheme.primary, width: 1.5)
          : BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
    );
    return PressRegion(
      onTap: onTap,
      shape: shape,
      fill: bg,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: selected
                    ? scheme.primary
                    : scheme.surfaceContainerHighest,
                shape: const CircleBorder(),
              ),
              child: GlyphIcon(
                icon,
                size: 18,
                color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.headline
                              .of(context, emphasized: true)
                              .copyWith(color: fg),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: ShapeDecoration(
                          color: selected
                              ? scheme.primary.withValues(alpha: 0.16)
                              : scheme.secondaryContainer,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(M3Corner.xs),
                          ),
                        ),
                        child: Text(
                          badge,
                          style: AppTextStyle.caption2
                              .of(context, emphasized: true)
                              .copyWith(
                                color: selected
                                    ? scheme.primary
                                    : scheme.onSecondaryContainer,
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: subFg),
                  ),
                ],
              ),
            ),
            if (selected)
              GlyphIcon(Glyphs.check, size: 18, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

class _PersonalizeStep extends StatelessWidget {
  const _PersonalizeStep({
    required this.darkMode,
    required this.onDarkModeChanged,
    required this.pureBlack,
    required this.onPureBlackChanged,
    required this.accentColor,
    required this.accentOptions,
    required this.onAccentChanged,
    required this.colorStyle,
    required this.colorStyleOptions,
    required this.onColorStyleChanged,
  });

  final int darkMode;
  final ValueChanged<int> onDarkModeChanged;
  final bool pureBlack;
  final ValueChanged<bool> onPureBlackChanged;
  final int accentColor;
  final List<OnboardingAccentOption> accentOptions;
  final ValueChanged<int> onAccentChanged;
  final ColorStyle colorStyle;
  final List<(ColorStyle style, String label)> colorStyleOptions;
  final ValueChanged<ColorStyle> onColorStyleChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '色彩、深色与纯黑快配',
          style: AppTextStyle.title2
              .of(context, emphasized: true)
              .copyWith(color: scheme.onSurface),
        ),
        const SizedBox(height: 12),
        SegmentedControl<int>(
          value: darkMode,
          onChanged: onDarkModeChanged,
          segments: const [(0, '跟随系统'), (1, '浅色'), (2, '深色')],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: ShapeDecoration(
            color: context.isM3
                ? scheme.surfaceContainer
                : SurfaceLevel.card.colorOf(scheme),
            shape: styleShape(context, context.isM3 ? M3Corner.lg : AppCorner.lg),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AMOLED 纯黑深色',
                      style: AppTextStyle.callout
                          .of(context, emphasized: true)
                          .copyWith(color: scheme.onSurface),
                    ),
                    Text(
                      '深色模式下启用纯黑底色与 5 阶容器分层',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Switch(value: pureBlack, onChanged: onPureBlackChanged),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '主题强调色',
          style: AppTextStyle.footnote
              .of(context, emphasized: true)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final opt in accentOptions) ...[
                GestureDetector(
                  onTap: () => onAccentChanged(opt.value),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          alignment: Alignment.center,
                          decoration: ShapeDecoration(
                            color: opt.isCycle ? null : opt.color,
                            gradient: opt.isCycle
                                ? const SweepGradient(
                                    colors: [
                                      Color(0xFFFF5252),
                                      Color(0xFFFFD740),
                                      Color(0xFF69F0AE),
                                      Color(0xFF40C4FF),
                                      Color(0xFFE040FB),
                                      Color(0xFFFF5252),
                                    ],
                                  )
                                : null,
                            shape: CircleBorder(
                              side: accentColor == opt.value
                                  ? BorderSide(color: scheme.onSurface, width: 2.5)
                                  : BorderSide.none,
                            ),
                          ),
                          child: accentColor == opt.value
                              ? GlyphIcon(
                                  Glyphs.check,
                                  size: 16,
                                  color: opt.color.computeLuminance() > 0.55
                                      ? Colors.black
                                      : Colors.white,
                                )
                              : null,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          opt.label,
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '配色方案',
          style: AppTextStyle.footnote
              .of(context, emphasized: true)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (style, label) in colorStyleOptions)
              FilterChip(
                label: label,
                selected: colorStyle == style,
                onSelected: (_) => onColorStyleChanged(style),
              ),
          ],
        ),
      ],
    );
  }
}

class _TipsStep extends StatelessWidget {
  const _TipsStep({required this.tips, this.wide = false});

  final List<OnboardingTipCard> tips;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '上手效率小贴士',
          style: AppTextStyle.title2
              .of(context, emphasized: true)
              .copyWith(color: scheme.onSurface),
        ),
        const SizedBox(height: 6),
        Text(
          '随时可以在「设置 → 外观与 MD Glass」或「关于」中重温此指南。',
          style: AppTextStyle.subheadline
              .of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 18),
        for (var i = 0; i < tips.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: ShapeDecoration(
              color: context.isM3
                  ? scheme.surfaceContainer
                  : SurfaceLevel.card.colorOf(scheme),
              shape: styleShape(context, context.isM3 ? M3Corner.lg : AppCorner.lg),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: scheme.primaryContainer,
                    shape: styleShape(context, 12),
                  ),
                  child: GlyphIcon(
                    tips[i].icon,
                    size: 20,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tips[i].title,
                        style: AppTextStyle.headline
                            .of(context, emphasized: true)
                            .copyWith(color: scheme.onSurface),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tips[i].description,
                        style: AppTextStyle.subheadline
                            .of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
