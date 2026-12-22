import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../../data/store.dart';
import '../dock_tab_ui.dart';
import '../palette.dart';
import '../routes.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';

/// TiebaFrosted 2.0 MD Glass 四屏欢迎页与首次使用指南。
class OnboardingPage extends StatelessWidget {
  const OnboardingPage({super.key, this.onCompleted, this.isModal = false});

  final VoidCallback? onCompleted;
  final bool isModal;

  void _finish(BuildContext context, FrostedSettings settings) {
    unawaited(settings.setV2WelcomeShown(true));
    if (onCompleted != null) {
      onCompleted!();
    } else if (isModal) {
      Navigator.of(context).maybePop();
    }
  }

  void _skip(
    BuildContext context,
    FrostedSettings settings,
    UiStyle initialStyle,
  ) {
    // 跳过时严格保持进入前的风格（新装/老用户默认为 Prism），永不反复弹出。
    if (!isModal && settings.uiStyle != initialStyle) {
      unawaited(settings.setUiStyle(initialStyle));
    }
    _finish(context, settings);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final store = context.watch<FrostedStore>();
    final scheme = context.colorScheme;
    final dark = context.isDark;
    final initialStyle = isModal ? settings.uiStyle : UiStyle.prism;

    final colorStyleOptions = settings.isM3
        ? const [
            (ColorStyle.expressive, 'Expressive'),
            (ColorStyle.fidelity, '品牌保真'),
            (ColorStyle.vivid, '鲜明'),
            (ColorStyle.tinted, '微染'),
            (ColorStyle.soft, '柔和'),
            (ColorStyle.monochrome, '单色'),
          ]
        : const [
            (ColorStyle.soft, '柔和'),
            (ColorStyle.vivid, '鲜明'),
            (ColorStyle.tinted, '微染'),
            (ColorStyle.monochrome, '单色'),
          ];

    final accentOptions = <OnboardingAccentOption>[
      for (final (argb, label) in accentPresets.take(6))
        OnboardingAccentOption(
          value: argb,
          label: argb == 0
              ? '壁纸取色'
              : label.replaceAll('（默认）', '').replaceAll('贴吧蓝', '默认蓝'),
          color: Color(accentArgbAt(argb, dark: dark)),
          isCycle: argb == accentHueCycle,
        ),
    ];

    final destinations = [
      for (final tab in settings.visibleDockTabs)
        NavigationDockDestination(glyph: tab.glyph, label: tab.label),
    ];

    return OnboardingFlow(
      appName: 'TiebaFrosted',
      appIcon: Container(
        width: 68,
        height: 68,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: scheme.primary,
          shape: styleShape(context, settings.isM3 ? M3Corner.lg : AppCorner.xl),
        ),
        child: GlyphIcon(
          FrostedGlyphs.forum,
          size: 34,
          color: scheme.onPrimary,
        ),
      ),
      currentStyle: settings.uiStyle,
      onStyleChanged: settings.setUiStyle,
      darkMode: settings.darkMode,
      onDarkModeChanged: settings.setDarkMode,
      pureBlack: settings.pureBlack,
      onPureBlackChanged: settings.setPureBlack,
      accentColor: settings.accentColor,
      accentOptions: accentOptions,
      onAccentChanged: settings.setAccentColor,
      colorStyle: settings.activeColorStyle,
      colorStyleOptions: colorStyleOptions,
      onColorStyleChanged: settings.setActiveColorStyle,
      isLoggedIn: store.isLoggedIn,
      sampleCardBuilder: (_) => const _TiebaSampleCard(),
      previewDestinations: destinations,
      highlights: const [
        OnboardingHighlight(
          icon: Glyphs.sparkles,
          title: 'Material 3 Expressive',
          subtitle: '动态色阶、分段圆角卡片、Expressive 悬浮底栏与弹性交互',
        ),
        OnboardingHighlight(
          icon: Glyphs.palette,
          title: 'AMOLED 纯黑与高对比',
          subtitle: '双风格皆可开启纯黑深色与无障碍对比度',
        ),
        OnboardingHighlight(
          icon: FrostedGlyphs.calendarCheck,
          title: '预测性返回与高效创作',
          subtitle: '原生预测性返回手势 + 智能避让 FAB，一触即签或发帖回复',
        ),
      ],
      tips: const [
        OnboardingTipCard(
          icon: FrostedGlyphs.dock,
          title: '底栏效率手势',
          description: '单击当前栏回顶，双击刷新，长按「我的」快速切号。',
        ),
        OnboardingTipCard(
          icon: Glyphs.tune,
          title: '排版与个性自由',
          description: '支持自定义背景图与 Monet 取色、5 分类独立字号字重、卡片/融合双评论样式与滚动自动隐藏。',
        ),
        OnboardingTipCard(
          icon: FrostedGlyphs.tablet,
          title: '平板双栏 · 一键全签 · 桌面快捷键',
          description: '平板/横屏自动切左侧栏 + 可拖拽双栏；首页一键全签推送进度通知；Windows 支持 Ctrl+1..4 / Ctrl+R / Esc。',
        ),
      ],
      onSkip: () => _skip(context, settings, initialStyle),
      onFinish: () => _finish(context, settings),
      onLoginFirst: () {
        unawaited(settings.setV2WelcomeShown(true));
        if (onCompleted != null) {
          onCompleted!();
        } else if (isModal) {
          Navigator.of(context).maybePop();
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) {
            unawaited(openLogin(context));
          }
        });
      },
    );
  }
}

class _TiebaSampleCard extends StatelessWidget {
  const _TiebaSampleCard();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return FrostedCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: scheme.primaryContainer,
                  shape: const CircleBorder(),
                ),
                child: GlyphIcon(
                  FrostedGlyphs.forum,
                  size: 15,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '贴吧样板动态',
                      style: AppTextStyle.callout
                          .of(context, emphasized: true)
                          .copyWith(color: scheme.onSurface),
                    ),
                    Text(
                      '刚刚 · MD Glass 2.0 预览',
                      style: AppTextStyle.caption2
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const FrostedTag(label: '贴吧热议'),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '轻点下方风格卡，即时感受 Prism 液态玻璃与 Material 3 Expressive 的色彩、圆角与控件反馈差异。',
            style: AppTextStyle.subheadline
                .of(context)
                .copyWith(color: scheme.onSurface),
          ),
        ],
      ),
    );
  }
}
