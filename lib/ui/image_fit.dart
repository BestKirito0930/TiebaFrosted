import 'dart:ui' show Size;

/// 宽高比（宽 / 高）。
double? aspectRatioOf(int width, int height) {
  if (width <= 0 || height <= 0) return null;
  return width / height;
}

/// 长图判定：高宽比达到 2.2 的长条图，列表里再怎么等比也塞不进一屏。
bool isLongImage(double? aspect) => aspect != null && aspect > 0 && 1 / aspect >= 2.2;

/// 列表里的单图预览尺寸：
/// - 普通图按真实宽高比铺满可用宽度，不作裁切；
/// - 长图按宽度铺满、高度截到 [maxHeight]（只能露开头一段，靠查看器放大看细节）。
({double width, double height, bool cropped}) imagePreviewSize({
  required double maxWidth,
  required double? aspect,
  required double maxHeight,
}) {
  if (maxWidth <= 0) return (width: 0, height: 0, cropped: false);
  final ratio = (aspect != null && aspect > 0) ? aspect : 4 / 3;
  final natural = maxWidth / ratio;
  if (natural > maxHeight) {
    return (width: maxWidth, height: maxHeight, cropped: true);
  }
  return (width: maxWidth, height: natural, cropped: false);
}

/// 查看器里长图的初始放大倍率：把 contain 后那条窄图撑满画布宽度，
/// 让文字一开始就看得清；普通图维持 1.0（完整居中显示）。
double longImageAutoScale({
  required double? aspect,
  required Size viewport,
  double maxScale = 3.0,
}) {
  if (!isLongImage(aspect) || viewport.width <= 0 || viewport.height <= 0) {
    return 1.0;
  }
  final displayedWidth = viewport.height * aspect!;
  if (displayedWidth <= 0) return 1.0;
  return (viewport.width / displayedWidth).clamp(1.0, maxScale);
}
