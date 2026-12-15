import 'dart:math' as math;
import 'dart:ui' show ImageFilter, MaskFilter, BlurStyle;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../render_safety.dart';

/// 液态玻璃面板：半透明磨砂底 + 顶部/边缘镜面描边（specular rim light）。
///
/// 它假设「背后是一层已经足够柔和的颜色」——也就是 [MeAura] 那种大面积弥散
/// 光晕。这种前提下再挂一层 [BackdropFilter] 在视觉上几乎没有差别，却要在
/// 滚动时逐帧回读背景，所以默认 [frost] 为 0；需要真磨砂（背后是内容而不是
/// 光晕）时再把 sigma 传进来。
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.tint,
    this.accent,
    this.radius = AppCorner.xxl,
    this.padding = EdgeInsets.zero,
    this.rim = 1,
    this.frost = 0,
    this.shadows = const [],
  });

  final Widget child;

  /// 玻璃底色。默认取 `surfaceBright`（亮色）/ `surfaceContainerHigh`（暗色）。
  final Color? tint;

  /// 透过玻璃能看到的取色；为空时只用中性玻璃底色。
  final Color? accent;
  final double radius;
  final EdgeInsetsGeometry padding;

  /// 镜面描边的强度，1 为设计值，0 等于没有描边。
  final double rim;

  /// 真磨砂的模糊半径；0 表示只靠半透明底出玻璃感。
  final double frost;
  final List<BoxShadow> shadows;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final corner = context.corner(radius);
    // iOS：超椭圆在 Impeller 上有绘制异常/崩溃报告（flutter#174100），
    // 这一页的玻璃面板改用圆角矩形——差几像素的圆角，换掉一条会崩的路径。
    final safe = frostedSafeRendering;
    final radiusBorder = BorderRadius.circular(corner);
    final shape = RoundedSuperellipseBorder(
      borderRadius: radiusBorder,
    );
    final base =
        tint ?? (dark ? scheme.surfaceContainerHigh : scheme.surfaceBright);
    final glow = accent;

    final fill = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            base.withValues(alpha: dark ? 0.54 : 0.68),
            base.withValues(alpha: dark ? 0.34 : 0.42),
          ],
        ),
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (shadows.isNotEmpty)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(corner),
                  boxShadow: shadows,
                ),
              ),
            ),
          ),
        if (frost > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: _clip(
                safe: safe,
                shape: shape,
                radius: radiusBorder,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: frost, sigmaY: frost),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: _clip(
              safe: safe,
              shape: shape,
              radius: radiusBorder,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  fill,
                  if (glow != null)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            glow.withValues(alpha: dark ? 0.16 : 0.10),
                            glow.withValues(alpha: dark ? 0.04 : 0.02),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: GlassRimPainter(
                corner: corner,
                dark: dark,
                strength: rim,
                roundedRect: safe,
              ),
            ),
          ),
        ),
        Padding(padding: padding, child: child),
      ],
    );
  }

  /// iOS 用 `ClipRRect`，其它平台保留超椭圆裁剪。
  static Widget _clip({
    required bool safe,
    required ShapeBorder shape,
    required BorderRadius radius,
    required Widget child,
  }) {
    if (safe) return ClipRRect(borderRadius: radius, child: child);
    return ClipPath(clipper: ShapeBorderClipper(shape: shape), child: child);
  }
}

/// 玻璃的镜面描边：外缘一圈随光线方向渐变的白色高光 + 顶面高光带 +
/// 底缘内阴影。三者叠起来才有「一块有厚度的玻璃」而不是一张半透明纸。
class GlassRimPainter extends CustomPainter {
  const GlassRimPainter({
    required this.corner,
    required this.dark,
    this.strength = 1,
    this.roundedRect = false,
  });

  final double corner;
  final bool dark;
  final double strength;

  /// true 时用圆角矩形画描边（iOS 保守绘制），false 时用超椭圆。
  final bool roundedRect;

  static const _white = Color(0xFFFFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || strength <= 0) return;
    final rect = Offset.zero & size;
    final round = math.min(corner, size.shortestSide / 2);
    double a(double value) => (value * strength).clamp(0.0, 1.0);

    // 1) 外缘镜面高光：左上最亮，中段几乎收起，右下留一点回光。
    //    刻意压得很淡：液态玻璃的边是一条光的转折，不是一圈描边。
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = dark ? 0.9 : 1.0
      // 描边先被自己糊掉半个像素：边是「光在玻璃上的转折」，不是一条线。
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.7)
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          _white.withValues(alpha: a(dark ? 0.34 : 0.60)),
          _white.withValues(alpha: a(dark ? 0.12 : 0.16)),
          _white.withValues(alpha: a(0.03)),
          _white.withValues(alpha: a(dark ? 0.10 : 0.16)),
        ],
        stops: const [0, 0.34, 0.72, 1],
      ).createShader(rect);
    if (roundedRect) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect.deflate(0.6), Radius.circular(round)),
        rimPaint,
      );
    } else {
      canvas.drawRSuperellipse(
        AppRadius.all(round).toRSuperellipse(rect.deflate(0.6)),
        rimPaint,
      );
    }

    final inner = rect.deflate(1.1);
    if (inner.width <= 2 || inner.height <= 2) return;
    final innerRound = math.max(round - 1.1, 0.0);
    canvas.save();
    if (roundedRect) {
      canvas.clipRRect(
        RRect.fromRectAndRadius(inner, Radius.circular(innerRound)),
      );
    } else {
      canvas.clipRSuperellipse(AppRadius.all(innerRound).toRSuperellipse(inner));
    }

    // 2) 顶面高光带：玻璃的第一折射面，越靠上越亮。
    final sheen = math.min(inner.height * 0.62, 86.0);
    final sheenRect = Rect.fromLTWH(0, 0, size.width, sheen);
    canvas.drawRect(
      sheenRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _white.withValues(alpha: a(dark ? 0.07 : 0.14)),
            _white.withValues(alpha: 0),
          ],
        ).createShader(sheenRect),
    );

    // 3) 底缘内阴影：给玻璃一点厚度与内折。
    final shade = math.min(inner.height * 0.4, 48.0);
    final shadeRect = Rect.fromLTWH(0, size.height - shade, size.width, shade);
    canvas.drawRect(
      shadeRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            const Color(0xFF000000).withValues(alpha: a(dark ? 0.16 : 0.035)),
            const Color(0x00000000),
          ],
        ).createShader(shadeRect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant GlassRimPainter oldDelegate) =>
      oldDelegate.corner != corner ||
      oldDelegate.dark != dark ||
      oldDelegate.strength != strength ||
      oldDelegate.roundedRect != roundedRect;
}
