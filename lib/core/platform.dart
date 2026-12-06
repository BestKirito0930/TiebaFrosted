import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// 桌面形态（Windows / Linux / macOS）：可缩放窗口、鼠标键盘、没有系统返回手势。
///
/// 与「平板」不是一回事：平板仍是手机那套触屏交互，只是屏幕大；桌面要换的是
/// 弹窗/顶栏的口径（`ViewScope.isMobile`）、滚动行为（鼠标拖动 + 常显滚动条）
/// 与侧滑返回（鼠标左键横拖会被当成返回手势，必须关掉）。
///
/// 判定用 `defaultTargetPlatform` 而不是 `dart:io` 的 `Platform`：前者在 widget
/// 测试里默认是 android（`debugDefaultTargetPlatformOverride` 可控），布局断言
/// 不会因为测试机是 Windows 就跑成桌面形态。prism_ui 也是按这个口径判的。
bool get frostedIsDesktop {
  if (kIsWeb) return false;
  return switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.linux ||
    TargetPlatform.macOS => true,
    _ => false,
  };
}

/// Android 专属能力（预测性返回、后台无头引擎、官方客户端转交…）。
bool get frostedIsAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
