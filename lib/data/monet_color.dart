/// 从一张图里挑一个 Material Monet（Material You）风格的种子色。
///
/// 不依赖 Android 壁纸取色服务：先把像素按 4 bit/通道 量化成小色块聚合，
/// 再按 Material Score 思路打分——先过滤掉接近黑白灰的色块，再在剩余颜色里
/// 偏向「面积大 + 彩度高」的那一档。拿到的种子色交给 prism 的
/// `seededColorScheme` 就能生成整套浅色 / 深色配色。
library;

import 'dart:math' as math;

import 'package:prism_ui/hct/hct.dart';

/// 4 bit/通道：每通道 16 档，最多 16³ = 4096 个小色块。
const int _quantizeBins = 1 << 12;

/// 至少占整张图多少比例的彩色色块才有资格参与 Monet 取色。
const double _minChromaticShare = 0.01;

/// 彩度低于这一档视为「接近黑白灰」，不参与彩色种子的竞争。
const double _chromaticThreshold = 10.0;

/// 从一串不透明 / 半透明 ARGB 像素里挑种子色；全是透明像素时返回 0。
///
/// 纯函数，只做计算不碰文件与 Flutter 引擎，方便单测直接喂像素。
int monetSeedArgbFromPixels(Iterable<int> pixels) {
  final counts = List<int>.filled(_quantizeBins, 0);
  final sumR = List<int>.filled(_quantizeBins, 0);
  final sumG = List<int>.filled(_quantizeBins, 0);
  final sumB = List<int>.filled(_quantizeBins, 0);
  var total = 0;
  for (final pixel in pixels) {
    final alpha = (pixel >> 24) & 0xFF;
    if (alpha < 128) continue;
    final r = (pixel >> 16) & 0xFF;
    final g = (pixel >> 8) & 0xFF;
    final b = pixel & 0xFF;
    final bin = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
    counts[bin]++;
    sumR[bin] += r;
    sumG[bin] += g;
    sumB[bin] += b;
    total++;
  }
  if (total == 0) return 0;

  final blocks = <({int argb, int count, Hct hct})>[];
  for (var bin = 0; bin < _quantizeBins; bin++) {
    final count = counts[bin];
    if (count == 0) continue;
    final r = sumR[bin] ~/ count;
    final g = sumG[bin] ~/ count;
    final b = sumB[bin] ~/ count;
    final argb = 0xFF000000 | (r << 16) | (g << 8) | b;
    blocks.add((argb: argb, count: count, hct: Hct.fromInt(argb)));
  }

  int? bestChromatic;
  var bestScore = -1.0;
  for (final block in blocks) {
    final hct = block.hct;
    if (hct.chroma < _chromaticThreshold) continue;
    final share = block.count / total;
    if (share < _minChromaticShare) continue;
    if (hct.tone < 15 || hct.tone > 95) continue;
    var score = share * 100 + (hct.chroma - _chromaticThreshold) * 0.55;
    if (hct.tone < 25 || hct.tone > 90) score *= 0.6;
    if (hct.hue >= 90 && hct.hue <= 110 && hct.chroma < 60) score *= 0.6;
    if (score > bestScore) {
      bestScore = score;
      bestChromatic = block.argb;
    }
  }
  if (bestChromatic != null) return bestChromatic;

  var fallbackCount = -1;
  var fallbackArgb = 0;
  for (final block in blocks) {
    if (block.count > fallbackCount) {
      fallbackCount = block.count;
      fallbackArgb = block.argb;
    }
  }
  return fallbackArgb;
}

/// 把种子色转成浅色 / 深色两档主色，与系统 Monet 的 tone 40 / tone 80 对齐。
///
/// 彩度封顶 72：过饱和的图片不会推出刺眼的主题色。
({int light, int dark}) monetSeedsFromArgb(int argb) {
  final source = Hct.fromInt(argb | 0xFF000000);
  final chroma = math.min(source.chroma, 72.0);
  return (
    light: Hct.from(source.hue, chroma, 40).toInt() | 0xFF000000,
    dark: Hct.from(source.hue, chroma, 80).toInt() | 0xFF000000,
  );
}
