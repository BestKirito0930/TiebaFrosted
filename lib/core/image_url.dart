/// 图片地址的小工具：识别动图，并按「动图优先」取地址。
///
/// 贴吧对一张 GIF 会同时下发好几个地址：`src` / `bigCdnSrc` / `big_pic` 这类
/// 是服务端现生成的静态首帧（jpg / webp），真正的动图放在 `dynamic` /
/// `dynamic_pic` / `origin_pic` 里。谁先谁后完全是服务端心情，早期按固定顺序
/// 取第一个非空值，动图就经常被静态首帧顶掉——表现是「图能看，但不会动」。
library;

import 'dart:typed_data';

/// 地址看着像动图（GIF / 带 `format=gif` 的 CDN 路径）。
///
/// 只看扩展名与查询参数，不发请求：动图解码代价高，还要跳过下采样，
/// 调用方（[RemoteImage]）要在建 provider 之前就知道。
bool looksAnimatedImageUrl(String url) {
  final lower = url.toLowerCase();
  return lower.contains('.gif') ||
      lower.contains('format=gif') ||
      lower.contains('ftp=gif');
}

/// 从候选地址里挑一个展示地址：
/// 先看有没有动图，有就取排在最前面的那个；否则退回「第一个非空」的旧行为。
///
/// [candidates] 按调用方原本的优先级排列，所以非动图场景与改造前逐字节一致。
String pickImageUrl(List<String> candidates) {
  for (final candidate in candidates) {
    if (candidate.isNotEmpty && looksAnimatedImageUrl(candidate)) {
      return candidate;
    }
  }
  for (final candidate in candidates) {
    if (candidate.isNotEmpty) return candidate;
  }
  return '';
}

/// 展示地址已经选成动图时，原图也必须落到同一张动图上。
///
/// 否则「查看原图」会从会动的 GIF 换成静态首帧，等于点一下就退化了。
String matchAnimatedOrigin({
  required String display,
  required String origin,
  required List<String> candidates,
}) {
  if (!looksAnimatedImageUrl(display)) return origin;
  if (looksAnimatedImageUrl(origin)) return origin;
  for (final candidate in candidates) {
    if (candidate.isNotEmpty && looksAnimatedImageUrl(candidate)) {
      return candidate;
    }
  }
  return display;
}

/// 按文件头判断是不是动图：GIF / APNG / 动画 WebP，与 URL 后缀无关。
///
/// 贴吧有些动图地址没有 `.gif` 后缀（CDN 直链或查询参数变体），只靠地址
/// 判断会漏掉，于是按缩小尺寸去解码；这里在拿到字节后再确认一次，是动图
/// 就保持原尺寸解码，别让缩放路径吃掉后续帧。
bool isAnimatedImageBytes(Uint8List bytes) {
  // GIF：GIF87a / GIF89a
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38 &&
      (bytes[4] == 0x37 || bytes[4] == 0x39) &&
      bytes[5] == 0x61) {
    return true;
  }
  // PNG：8 字节签名后按 chunk 走到 IDAT 之前，找 APNG 的 acTL。
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    var offset = 8;
    while (offset + 12 <= bytes.length) {
      final length =
          (bytes[offset] << 24) |
          (bytes[offset + 1] << 16) |
          (bytes[offset + 2] << 8) |
          bytes[offset + 3];
      final type = String.fromCharCodes(bytes, offset + 4, offset + 8);
      if (type == 'acTL') return true;
      if (type == 'IDAT' || type == 'IEND') return false;
      if (length < 0 || length > bytes.length) return false;
      offset += 12 + length;
    }
    return false;
  }
  // WebP：RIFF....WEBP，后面按 chunk 找动画标记 ANIM / ANMF。
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    var offset = 12;
    while (offset + 8 <= bytes.length) {
      final type = String.fromCharCodes(bytes, offset, offset + 4);
      if (type == 'ANIM' || type == 'ANMF') return true;
      final length =
          bytes[offset + 4] |
          (bytes[offset + 5] << 8) |
          (bytes[offset + 6] << 16) |
          (bytes[offset + 7] << 24);
      if (length < 0 || length > bytes.length) return false;
      offset += 8 + length + (length & 1);
    }
  }
  return false;
}
