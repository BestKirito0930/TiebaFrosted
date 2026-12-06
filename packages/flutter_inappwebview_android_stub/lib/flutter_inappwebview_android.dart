/// `flutter_inappwebview` 的 Android 实现空壳。
///
/// 为什么存在：本项目的 Android / iOS 网页登录用 `webview_flutter`，
/// `flutter_inappwebview` 只用来在 Windows 上开 WebView2。可它 1.1.3 的
/// `android/build.gradle` 还写着 `getDefaultProguardFile('proguard-android.txt')`
/// 和 `lintOptions`，在当前工程的 AGP 9.1 上**配置阶段**就抛
/// `is no longer supported`，导致 `flutter build apk` 直接失败。
///
/// 这里用 `dependency_overrides` 把它换成没有 `android/` 目录的空壳：
/// Android 构建不再评估那份 Gradle 脚本，Windows / iOS 的实现不受任何影响。
/// 等上游把 `flutter_inappwebview_android` 升到 AGP 9 兼容版本后，
/// 删掉本包和 `pubspec.yaml` 里的 `dependency_overrides` 即可。
library;

/// Flutter 只会为带 `dartPluginClass` 的插件生成注册调用，这里什么都不用做：
/// Android 侧从不构造 `InAppWebView`，`InAppWebViewPlatform.instance` 保持默认
/// （被误用到时会抛 `UnimplementedError`，正好暴露「用错平台」）。
class StubInAppWebViewAndroid {
  const StubInAppWebViewAndroid._();

  static void registerWith() {}
}
