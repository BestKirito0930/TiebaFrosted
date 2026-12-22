import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/custom_images.dart';
import '../../data/settings.dart';
import '../../data/updater.dart';
import '../routes.dart';
import '../theme.dart';
import '../widgets/glyphs.dart';

/// 2.0「求 Star」页：第二次进入时整页盖在主壳之前，看到过一次就永不再弹。
///
/// 触发规则与启动计数都在 [FrostedSettings.registerLaunch]，这里只管两件事：
///
/// - **显示即记账**：页面一挂载就把 `v2_star_asked` 落盘。哪怕用户当场切走、
///   按返回或者杀掉进程，之后任何一次冷启动都不会再弹这一页；
/// - 把话说完：为什么值得点、点哪里、不点会怎样（什么也不会发生）。
class StarRequestPage extends StatefulWidget {
  const StarRequestPage({super.key, required this.onDone});

  /// 看完了（点了按钮或按了返回）：主壳该接回来了。
  final VoidCallback onDone;

  /// 标题文案，测试与「关于」里的入口共用同一份。
  static const title = '给 TiebaFrosted 点个 Star';

  @override
  State<StarRequestPage> createState() => _StarRequestPageState();
}

class _StarRequestPageState extends State<StarRequestPage> {
  @override
  void initState() {
    super.initState();
    // 显示即记账：这一刻就算「触发过」，哪怕立刻被杀掉也不会再弹第二次。
    //
    // 记账会 notifyListeners，而 initState 是在父级 build 里跑的——当场通知
    // 就是「build 期间 markNeedsBuild」。等这一帧画完再记，结果一样，也不炸。
    final settings = context.read<FrostedSettings>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(settings.markV2StarAsked());
    });
  }

  void _openRepo() {
    // 先把浏览器拉起来再收页：openExternalUrl 的前半段还要用这个 context 读设置。
    unawaited(openExternalUrl(context, FrostedUpdater.repoUrl));
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    // 设了自定义背景图就把底色让出来，和主壳一样透过去看壁纸。
    final hasBackground = storedImageExists(
      context.read<FrostedSettings>().backgroundImagePath,
    );

    return PopScope(
      // 返回键按成「看完了」：回主壳，而不是把应用退掉。
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onDone();
      },
      child: Surface(
        color: hasBackground ? const Color(0x00000000) : context.pageFill,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 28, 28, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _StarEmblem(),
                    const SizedBox(height: 18),
                    Text(
                      StarRequestPage.title,
                      textAlign: TextAlign.center,
                      style: AppTextStyle.title1
                          .of(context, emphasized: true)
                          .copyWith(color: scheme.onSurface),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'TiebaFrosted 一直免费、无广告、不碰你的账号。项目没有收入，'
                      'GitHub 上的一颗 Star 就是它最实在的推广位。',
                      textAlign: TextAlign.center,
                      style: AppTextStyle.subheadline
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant, height: 1.5),
                    ),
                    const SizedBox(height: 22),
                    const _StarReason(
                      icon: FrostedGlyphs.shield,
                      title: '开源 · GPL-3.0',
                      subtitle: '没有广告、没有会员，也不会上传你的 BDUSS',
                    ),
                    const SizedBox(height: 10),
                    const _StarReason(
                      icon: FrostedGlyphs.flame,
                      title: 'Star 是唯一的榜单',
                      subtitle: '仓库被收藏得越多，下一位吧友越容易搜到它',
                    ),
                    const SizedBox(height: 10),
                    const _StarReason(
                      icon: FrostedGlyphs.refresh,
                      title: '更新都来自反馈',
                      subtitle: '每个版本里修的问题，大多是吧友在 issue 里提的',
                    ),
                    const SizedBox(height: 26),
                    SizedBox(
                      height: 52,
                      width: double.infinity,
                      child: FilledButton(
                        key: const ValueKey('star-ask-go'),
                        onPressed: _openRepo,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GlyphIcon(
                              FrostedGlyphs.star,
                              size: 18,
                              color: scheme.onPrimary,
                            ),
                            const SizedBox(width: 8),
                            const Text('去 GitHub 点 Star'),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: widget.onDone,
                      child: const Text('先不用了'),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '这一页只出现这一次；以后想点，随时可以在「设置 → 关于」里找到它。',
                      textAlign: TextAlign.center,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: context.inkTertiary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 页首那颗发光的星：外圈是主题色的柔光，内圈是实心星徽。
class _StarEmblem extends StatelessWidget {
  const _StarEmblem();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Center(
      child: Container(
        width: 112,
        height: 112,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          shape: const CircleBorder(),
          gradient: RadialGradient(
            colors: [
              scheme.primaryContainer.withValues(alpha: 0.85),
              scheme.tertiaryContainer.withValues(alpha: 0.25),
              const Color(0x00000000),
            ],
          ),
        ),
        child: Container(
          width: 76,
          height: 76,
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: scheme.primary,
            shape: const CircleBorder(),
          ),
          child: GlyphIcon(
            FrostedGlyphs.star,
            size: 40,
            color: scheme.onPrimary,
          ),
        ),
      ),
    );
  }
}

/// 一条「为什么值得点 Star」的理由。
class _StarReason extends StatelessWidget {
  const _StarReason({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final Glyph icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final isM3 = context.isM3;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: ShapeDecoration(
        color: isM3
            ? scheme.surfaceContainer
            : SurfaceLevel.card.colorOf(scheme),
        shape: styleShape(context, isM3 ? M3Corner.lg : AppCorner.lg),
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
              icon,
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
                  title,
                  style: AppTextStyle.callout
                      .of(context, emphasized: true)
                      .copyWith(color: scheme.onSurface),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
