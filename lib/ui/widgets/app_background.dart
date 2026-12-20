import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/custom_images.dart';
import '../../data/settings.dart';

/// 铺在整棵应用树底下的自定义背景图。
///
/// 必须放在根 `PrismApp.builder` 的 Navigator 前面：各页面半透明表面
/// （`frostedTheme(backdrop: true)`）从上方透出来，顶栏与底栏毛玻璃也采样到它。
/// 只订阅路径与模糊度，列表滚动不会触发重建。
class FrostedAppBackground extends StatelessWidget {
  const FrostedAppBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final (:path, :blur) = context
        .select<FrostedSettings, ({String path, int blur})>(
          (settings) => (
            path: settings.backgroundImagePath,
            blur: settings.backgroundBlur,
          ),
        );
    if (!storedImageExists(path)) return const SizedBox.expand();
    final scheme = context.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final fallback = SurfaceLevel.page
        .colorOf(scheme)
        .withValues(alpha: 1.0);
    return IgnorePointer(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          alignment: Alignment.topLeft,
          children: [
            ColoredBox(color: fallback),
            FrostedImageBackdrop(
              path: path,
              blur: blur,
              scrim: dark
                  ? const Color(0x4D000000)
                  : const Color(0x1FFFFFFF),
            ),
          ],
        ),
      ),
    );
  }
}

/// 一张铺满父级的本地背景图，可选实时高斯模糊与压暗蒙层。
///
/// 应用根背景与自定义背景设置页预览共用这一套实现。
class FrostedImageBackdrop extends StatelessWidget {
  const FrostedImageBackdrop({
    super.key,
    required this.path,
    this.blur = 0,
    this.fit = BoxFit.cover,
    this.scrim,
    this.decodeWidth = 1440,
  });

  final String path;

  /// 高斯模糊 sigma（0–30）。
  final int blur;
  final BoxFit fit;
  final Color? scrim;

  /// 解码宽度上限（物理像素）；背景不需要原图分辨率，默认 1440 足够。
  final int? decodeWidth;

  @override
  Widget build(BuildContext context) {
    if (!storedImageExists(path)) return const SizedBox.expand();
    final file = File(path);
    final width = decodeWidth;
    final image = SizedBox.expand(
      child: Image.file(
        file,
        fit: fit,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        cacheWidth: width,
        errorBuilder: (context, error, stack) => const SizedBox.expand(),
      ),
    );
    Widget result;
    if (blur > 0) {
      final sigma = blur.toDouble();
      result = LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.hasBoundedWidth ? constraints.maxWidth : 0.0;
          final h = constraints.hasBoundedHeight ? constraints.maxHeight : 0.0;
          final margin = sigma * 3;
          final sx = w > 0 ? (w + margin * 2) / w : 1.0;
          final sy = h > 0 ? (h + margin * 2) / h : 1.0;
          return ClipRect(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.diagonal3Values(sx, sy, 1),
                child: image,
              ),
            ),
          );
        },
      );
    } else {
      result = image;
    }
    final tint = scrim;
    if (tint == null) return result;
    return Stack(
      fit: StackFit.expand,
      alignment: Alignment.topLeft,
      children: [result, ColoredBox(color: tint)],
    );
  }
}
