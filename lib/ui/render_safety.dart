import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// iOS 上是否要走「保守绘制」。
///
/// 起因是「切到『我的』页闪退」：这一页会把头像取色光晕（多层径向渐变）再套一层
/// `ImageFiltered` 模糊 + `ShaderMask(dstIn)` 收边。这套组合在 Impeller 上要开一层
/// 离屏图层再回读，iOS 走的就是 Impeller（Android 版在 Manifest 里关掉了它），
/// 于是同一份 Dart 代码只在 iOS 上崩。Flutter 侧对应的公开问题：
/// - [flutter#130765] tile mode / saveLayer + blur 在 Impeller 上的裁剪异常；
/// - [flutter#174100] 超椭圆在 Impeller 下绘制不正确；
/// - [flutter#139449] 带 ImageFilter.blur 的页面前后台切换时的问题。
///
/// 所以 iOS 上不再把模糊与遮罩叠成图层：光晕改成在同一个 painter 里直接画渐变，
/// 玻璃面板的圆角也从超椭圆退回圆角矩形。视觉差别只有几像素，但少掉两层离屏图层。
///
/// 桌面与 Android 保持原样（Android 走 Skia，这套绘制已经稳定跑了几个版本）。
bool get frostedSafeRendering =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
