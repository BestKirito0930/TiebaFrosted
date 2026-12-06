# flutter_inappwebview_android 空壳

**这不是一个真正的插件实现，只是为了不带着它的 Android 部分构建。**

## 为什么

- 本项目的 Android / iOS 网页登录用 `webview_flutter`（系统 WebView），
  用不着 `flutter_inappwebview`。
- `flutter_inappwebview` 只在 **Windows** 上用：登录页要从 WebView2 的
  cookie manager 里读 HttpOnly 的 `BDUSS` / `STOKEN`，还要拦导航把站外链接
  交给系统浏览器 —— `webview_flutter` 没有 Windows 实现，`webview_windows`
  又只有 `clearCookies()`，两条路都走不通。
- 但 `flutter_inappwebview` 这个伞包会把 `flutter_inappwebview_android` 一起
  拉进 Android 构建，而它的 `android/build.gradle` 还是老写法：

  ```groovy
  proguardFiles getDefaultProguardFile('proguard-android.txt'), 'proguard-rules.pro'
  lintOptions { disable 'InvalidPackage' }
  ```

  AGP 9.1 已经移除 `proguard-android.txt`（要求 `proguard-android-optimize.txt`），
  于是 `flutter build apk` 在**配置阶段**就失败：

  ```
  `getDefaultProguardFile('proguard-android.txt')` is no longer supported since it includes `-dontoptimize`
  ```

## 怎么用

`pubspec.yaml`：

```yaml
dependency_overrides:
  flutter_inappwebview_android:
    path: packages/flutter_inappwebview_android_stub
```

这个包没有 `android/` 目录，也没有原生代码，只声明了一个空的
`dartPluginClass`，所以 Android 构建完全不会碰到那份 Gradle 脚本；
Windows / iOS / macOS 的实现不受影响（`flutter_inappwebview` 伞包的 Dart API
仍然完整可用）。

## 什么时候可以删掉

上游把 `flutter_inappwebview_android` 升到 AGP 9 兼容（改用
`proguard-android-optimize.txt`、去掉 `lintOptions`）并发布之后：
删掉本包、删掉 `dependency_overrides` 里那三行，跑一遍 `flutter build apk`
确认即可。
