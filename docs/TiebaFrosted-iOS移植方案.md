# TiebaFrosted iOS 移植方案

> 基线：仓库 `34079ae`（v1.1.5+13），88 个 Dart 文件 / 27,922 行非空代码，1 个 Kotlin 文件 / 304 行非空代码，18 个测试文件 / 3,231 行。
> 对象：TiebaFrosted（Flutter 客户端），不是 `TiebaLite`（Kotlin/Compose 原版）。
> 可信度说明：Dart 侧结论均来自源码核对；Flutter SDK 模板与插件行为来自本机 SDK 与 pub 缓存；**Swift 代码是设计稿，本机为 Windows，未经 macOS 编译验证**。

## 0. 一页结论

| 项 | 结论 |
|---|---|
| 要不要重写 | **不要**。加一个 iOS 目标即可：真正的平台耦合只有 1 个通道封装文件 + 9 处零散分支与清单配置（§1.2 全量） |
| 要新写什么 | 1 个 Swift 文件（约 380 行），1:1 实现现有 4 个 `MethodChannel` + 1 个 `EventChannel`；对照物是 `MainActivity.kt` 的 304 行 |
| Dart 改动量 | 7 个文件、9 处改动、< 1 人日，全部是旁路判断，不动协议层与 UI 结构 |
| 硬前置 | macOS + Xcode（当前 Flutter 模板 `IPHONEOS_DEPLOYMENT_TARGET = 15.0`）、Apple Developer Program（$99/年）、CocoaPods |
| 工期 | P0–P5 约 9–12 人日；含真机调试缓冲按 **2–3 周** 排 |
| 最大功能缺口 | iOS 抢不到 `https://tieba.baidu.com` 的 Universal Link（AASA 必须由百度域名托管），网页「App内查看」无法直达 App |
| 最大技术风险 | 液态玻璃 shader 依赖 Impeller；Android 版明确关掉了 Impeller，iOS 只能按 Impeller 验证 |
| 最大商业风险 | App Store 审核（5.2.1 第三方服务授权、4.1 山寨），预期通过率低，**主分发走 TestFlight 内测** |

---

## 1. 现状盘点

### 1.1 分层与规模

| 层 | 文件 | 行数（非空） | iOS 相关性 |
|---|---|---|---|
| `lib/ui/` | 64 | 17,768 | 依赖 `prism_ui`（纯 Dart，无原生代码）；`predictive_back.dart` 是 Android 专属 API |
| `lib/data/` | 15 | 8,898 | 3 个文件碰平台：`native_channels` / `oksign_notifier` / `updater` |
| `lib/core/` | 7 | 1,020 | 纯 Dart（签名、CUID、ProtoWire、链接解析） |
| `lib/*.dart` | 2 | 236 | `_loadMonet` 一处平台行为 |
| `test/` | 18 | 3,231 | 全部与平台无关，可直接在 macOS 跑 |

协议层（`proto_codec.dart` 80 KB、`api.dart` 56 KB、`signer.dart`、`cuid.dart`）是纯 Dart，**不需要任何移植**。这是本方案成立的前提。

### 1.2 平台耦合点（全量）

| 位置 | 内容 | iOS 处理 |
|---|---|---|
| `lib/data/native_channels.dart:7-11` | 4 个 MethodChannel + 1 个 EventChannel 的 Dart 契约（含 v1.1.4 新增的 `readTiebaCookies`） | **不改**，Swift 侧同名实现 |
| `android/.../MainActivity.kt:21-25` | 上述通道的 Kotlin 实现（304 行） | 重写为 Swift，见 §3 |
| `lib/data/oksign_notifier.dart:23-24` | `defaultTargetPlatform == android` 门禁 | 保持门禁，或补 Darwin 分支（可选） |
| `lib/data/updater.dart:95` | 更新只认 `.apk` 附件 | 加 iOS 分支：跳转发布页 / TestFlight |
| `lib/app.dart:70-84` | `DynamicColorPlugin.getSystemSeeds()` | 已 `catch` 降级；建议加平台早退 |
| `lib/ui/predictive_back.dart` | Android 13+ 预测性返回（`PredictiveBackEvent`） | iOS 不会派发该事件，代码空转即可；但设置项必须隐藏 |
| `lib/ui/pages/settings_habit_page.dart:139` | 「预测性返回手势」开关 | iOS 上隐藏这一行 |
| `android/.../AndroidManifest.xml:32-52` | 深链 intent-filter（三种 scheme） | iOS 只能注册自定义 scheme，见 §6 |
| `android/.../AndroidManifest.xml:13-14` | `roundIcon`、`enableOnBackInvokedCallback` | 纯 Android 配置，不要照搬 |
| `android/.../AndroidManifest.xml:58-60` | `EnableImpeller = false` | iOS 无此开关可用，见 §7.1 |
| `lib/app.dart:19-32` | 全局 `ClampingScrollPhysics` | iOS 是否保留是产品决策，见 §5 |

其余 80 余个文件（页面、组件、主题、缓存、数据库）**零改动**；`nav.dart` 里新加的 `PredictiveBackHost` 包装在 iOS 上是空转，不需要拆。

### 1.3 已经"为 iOS 准备好"的部分

核对过的证据，这些点不需要额外工作：

- **`prism_ui` 没有一行原生代码**（CHANGELOG 0.1.0 明示 "No native code"），全部是 Dart + 3 个 fragment shader。
- **字体**：`prism_ui/lib/theme_data.dart:101` 为 iOS 映射系统字体；`lib/ui/theme.dart:71-78` 的 fallback 首位就是 `PingFang SC`。
- **返回手势**：`prism_ui/lib/drag_back.dart:93-96` 的 overdrag 注释即按 iOS 回弹建模；导航全部走 `nav.dart:11` 的 `CardPageRoute(dragBackEnabled: true)`。
- **触感**：全仓只用 `lightImpact` / `mediumImpact` / `selectionClick`，iOS 均有对应 `UIFeedbackGenerator`，不需要改。
- **滚动**：`lib/ui/widgets/refresh.dart` 的下拉刷新是自绘指针跟随，不依赖 overscroll，换 `BouncingScrollPhysics` 也不会坏。
- **Cookie 可读**：`webview_flutter_wkwebview` 的 cookie 管理器默认绑 `WKWebsiteDataStore.default()`（`lib/src/webkit_webview_cookie_manager.dart:23`），登录 WebView 写入的 BDUSS 对原生可读——这是登录能打通的关键。
- **登录取凭据的方式对 iOS 友好**：v1.1.4 起 `login_page.dart:88` 走 `readTiebaCookies()`，它只依赖 `readRaw`（`native_channels.dart:47`），不依赖任何 Android 专有结构；Swift 侧只要把域名排序做对（§3.3），回帖/收藏的登录态问题不会在 iOS 复发。
- **预测性返回是空转**：`predictive_back.dart:57` 的 `handleStartBackGesture` 只在 Android 派发 `PredictiveBackEvent` 时触发，iOS 上永远不回调，`PredictiveBackHost` 包装可以原样保留。
- **`dynamic_color` 无 iOS 平台**（`pubspec.yaml` 只声明 android/linux/macos/windows），调用必抛 `MissingPluginException`，而 `app.dart:81` 已 `on Object` 兜住。

---

## 2. 方案选型

### 2.1 三个选项

| 方案 | 工作量 | 复用 | 代价 |
|---|---|---|---|
| **A. 复用 Flutter，加 iOS 目标** | 2–3 周 | 协议、签名、缓存、主题、全部页面 | 仍是 Flutter 引擎（包体 ~60 MB、启动 ~1 s、非原生控件） |
| B. SwiftUI 重写 | 3–6 个月 | 只能复用设计稿 | `proto_codec` / `api` / `signer` 全部重写；风控细节重调 |
| C. WebView 套壳 | 1 周 | 无 | 贴吧网页版功能残缺，登录态、发帖、图片全废 |

**选 A。** B 的成本不是线性的：贴吧协议层约 137 KB Dart（`proto_codec.dart` 80 KB + `api.dart` 56 KB）里塞满了字段偏移、签名顺序、UA/版本号组合的经验值（`api.dart:84-304`），重写等于把过去几个月的逆向成果再赌一次。C 不成立。

### 2.2 为什么是"加目标"而不是"新建工程"

`flutter create --platforms=ios .` 只生成 `ios/` 目录，不动 `lib/`、不动 `pubspec.yaml` 的 dependencies。当前 `pubspec.lock` 里所有插件（`webview_flutter` 4.14.1、`flutter_local_notifications` 23.0.3、`sqflite` 2.4.6、`image_picker` 1.2.4、`video_player` 2.14.1、`path_provider` 2.1.6、`package_info_plus` 8.3.1）都有 iOS 实现，**不需要替换或新增任何依赖**。

唯一要注意的是 `compileSdk = 37` + desugaring（`android/app/build.gradle.kts:9,14`）是 Android 专属约束，与 iOS 无关，别在移植时误删。

---

## 3. 原生层移植：Kotlin → Swift

### 3.1 通道对照

Dart 契约不变是硬要求（`native_channels.dart` 一行不改），因此方法名、参数名、返回类型必须逐字一致：

| 通道 | 方法 | Kotlin（Android） | Swift（iOS） |
|---|---|---|---|
| `frosted/cookies` | `read` | 4 个域 `CookieManager.getCookie` 合并 | `WKWebsiteDataStore.default().httpCookieStore.getAllCookies`，筛 `baidu.com` |
| | `readRaw` | `getCookie(url)` | 同上，按 domain 拼 `k=v; ...`；**必须把 host-only 的贴吧 cookie 排在最后**，见 §3.2 ⑤ |
| | `inject` | `setCookie(... Domain=.baidu.com)` ×4 域 | `HTTPCookie(properties:)` 逐条 `setCookie` |
| | `clear` | `removeAllCookies` + `WebStorage.deleteAllData` | `removeData(ofTypes:modifiedSince:)` 清 cookie/缓存/localStorage |
| `frosted/media` | `saveImage` | MediaStore.Images 插入流 | `PHPhotoLibrary` + `creationRequestForAsset(from:)` |
| | `saveVideo` | MediaStore.Video 插入流 | `creationRequestForAssetFromVideo(atFileURL:)` |
| `frosted/browser` | `open` | `ACTION_VIEW` | `UIApplication.shared.open` |
| | `initialLink` | `intent.dataString`（消费一次） | Scene 冷启动 `connectionOptions.urlContexts` |
| `frosted/share` | `shareText` | `ACTION_SEND` + chooser | `UIActivityViewController` |
| `frosted/deeplink` | stream | `onNewIntent` → sink / 排队 | `scene(_:openURLContexts:)` → sink / 排队 |

### 3.2 五个必须踩准的 iOS 细节

**① 注册时机。** 当前 Flutter 模板已是 UIScene 生命周期（`AppDelegate: FlutterImplicitEngineDelegate` + `SceneDelegate: FlutterSceneDelegate`），通道要在引擎初始化回调里注册，不能再沿用 `GeneratedPluginRegistrant.register(with: self)` 的老写法：

```swift
func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
  GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  FrostedChannels.register(with: engineBridge.pluginRegistry)
}
```

**② 冷启动与热启动分开。** Android 靠 `intent.dataString`（冷）和 `onNewIntent`（热）分两条路，iOS 对应 `SceneDelegate` 的两个方法，且**冷启动的 URL 会早于 Flutter 引擎就绪到达**，必须先在原生侧存住等 Dart 来取——这正是 Kotlin 里 `initialDeepLink` 变量的作用：

```swift
class SceneDelegate: FlutterSceneDelegate {
  override func scene(_ scene: UIScene,
                      willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    if let url = connectionOptions.urlContexts.first?.url {
      FrostedChannels.shared.rememberColdStart(url)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    URLContexts.forEach { FrostedChannels.shared.deliver($0.url) }
    super.scene(scene, openURLContexts: URLContexts)
  }
}
```

`FlutterSceneDelegate` 自己会把事件转发给插件（`FlutterSceneDelegate.mm:73-75`），所以 `super` 必须调用，否则会截断其他插件的 URL 处理。

**③ 线程。** `PHPhotoLibrary`、`WKWebsiteDataStore` 的回调都不在主线程，`FlutterResult` 必须回主线程再调，否则偶发崩溃；Android 侧 `result.success` 天然在主线程，容易在 Swift 里漏掉。

**④ 类型映射。** `Uint8List` 在 iOS 侧是 `FlutterStandardTypedData`，`as? Data` 永远为 nil——`saveImage` 的 `bytes` 必须走 `.data`。反过来，Swift 的 `Data` 写回 Dart 也要包成 `FlutterStandardTypedData(data:)`。这是 Kotlin（`ByteArray` 直接可用）到 Swift 最容易静默失败的一处。

**⑤ Cookie 排序。** v1.1.4 修过一个真实 bug：`passport.baidu.com` / `wappass.baidu.com` 也会种 `STOKEN`，那是网页登录凭证，贴吧写接口（回帖、收藏）不认；混进来就变成「帖子能看、回帖收藏说未登录」。Android 侧靠 `cookieUrls.keys.reversed()` 让贴吧域名最后覆盖（`MainActivity.kt:173-176`）。

iOS 的 `WKHTTPCookieStore` 一次返回全部 cookie，没有"按 URL 取"的语义，所以 Swift 侧必须做同样的覆盖顺序：**先输出 `.baidu.com` 这类宽域 cookie，最后输出 `tieba.baidu.com` 的 host-only cookie**。顺序反了，这个 bug 会在 iOS 上原样复发，而且极难查。

### 3.3 通道实现骨架

```swift
import Flutter
import Photos
import UIKit
import WebKit

/// 与 Android `MainActivity.kt` 一一对应的四个 MethodChannel 与一个 EventChannel。
final class FrostedChannels: NSObject {
  static let shared = FrostedChannels()

  private var sink: FlutterEventSink?
  private var pending: [String] = []
  private var coldStart: String?

  static func register(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "FrostedChannels") else { return }
    let messenger = registrar.messenger()
    let owner = shared

    FlutterMethodChannel(name: "frosted/cookies", binaryMessenger: messenger)
      .setMethodCallHandler { owner.cookies($0, $1) }
    FlutterMethodChannel(name: "frosted/media", binaryMessenger: messenger)
      .setMethodCallHandler { owner.media($0, $1) }
    FlutterMethodChannel(name: "frosted/browser", binaryMessenger: messenger)
      .setMethodCallHandler { owner.browser($0, $1) }
    FlutterMethodChannel(name: "frosted/share", binaryMessenger: messenger)
      .setMethodCallHandler { owner.share($0, $1) }
    FlutterEventChannel(name: "frosted/deeplink", binaryMessenger: messenger)
      .setStreamHandler(owner)
  }

  // MARK: - cookies

  private func cookies(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "read":
      allCookies { result($0) }
    case "readRaw":
      let url = (call.arguments as? [String: Any])?["url"] as? String ?? "https://tieba.baidu.com"
      rawCookie(for: url) { result($0) }
    case "inject":
      let map = (call.arguments as? [String: Any])?["cookies"] as? [String: String] ?? [:]
      plant(map) { result(nil) }
    case "clear":
      wipe { result(nil) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// `WKHTTPCookieStore` 没有"按 URL 取"的接口，只能自己按 domain 筛。
  /// 宽域（`.baidu.com`）在前、host-only（`tieba.baidu.com`）在后，
  /// 与 Android `cookieUrls.keys.reversed()` 的覆盖顺序一致。
  private func rawCookie(for url: String, _ done: @escaping (String) -> Void) {
    let host = URL(string: url)?.host ?? "tieba.baidu.com"
    WKWebsiteDataStore.default().httpCookieStore.getAllCookies { stored in
      let matching = stored.filter { cookie in
        let domain = cookie.domain.hasPrefix(".") ? String(cookie.domain.dropFirst()) : cookie.domain
        let applies = host == domain || host.hasSuffix(".\(domain)")
        return applies && !cookie.name.isEmpty && !cookie.value.isEmpty
      }
      let header = (matching.filter { $0.domain != host } + matching.filter { $0.domain == host })
        .map { "\($0.name)=\($0.value)" }
        .joined(separator: "; ")
      done(header)
    }
  }

  private func allCookies(_ done: @escaping ([String: String]) -> Void) {
    WKWebsiteDataStore.default().httpCookieStore.getAllCookies { stored in
      let baidu = stored.filter { $0.domain.hasSuffix("baidu.com") && !$0.name.isEmpty && !$0.value.isEmpty }
      var merged: [String: String] = [:]
      // 与 rawCookie 同一套覆盖顺序：宽域先写，tieba 的 host-only 最后覆盖。
      for cookie in baidu where cookie.domain != "tieba.baidu.com" { merged[cookie.name] = cookie.value }
      for cookie in baidu where cookie.domain == "tieba.baidu.com" { merged[cookie.name] = cookie.value }
      done(merged)
    }
  }

  private func plant(_ cookies: [String: String], _ done: @escaping () -> Void) {
    let store = WKWebsiteDataStore.default().httpCookieStore
    let group = DispatchGroup()
    let expiry = Date(timeIntervalSinceNow: 60 * 60 * 24 * 30)
    for (name, value) in cookies where !name.isEmpty && !value.isEmpty {
      for domain in [".baidu.com", ".tieba.baidu.com"] {
        let props: [HTTPCookiePropertyKey: Any] = [
          .name: name, .value: value, .domain: domain, .path: "/",
          .secure: "TRUE", .expires: expiry,
        ]
        guard let cookie = HTTPCookie(properties: props) else { continue }
        group.enter()
        store.setCookie(cookie) { group.leave() }
      }
    }
    group.notify(queue: .main) { done() }
  }

  private func wipe(_ done: @escaping () -> Void) {
    let types: Set<String> = [
      WKWebsiteDataTypeCookies, WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache,
      WKWebsiteDataTypeLocalStorage, WKWebsiteDataTypeSessionStorage,
      WKWebsiteDataTypeOfflineWebApplicationCache,
    ]
    WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast) {
      DispatchQueue.main.async { done() }
    }
  }

  // MARK: - media

  private func media(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "saveImage":
      // Uint8List 到 iOS 是 FlutterStandardTypedData，不是 Data——直接 `as? Data` 会永远 nil。
      guard let typed = args["bytes"] as? FlutterStandardTypedData,
            let image = UIImage(data: typed.data) else {
        result(FlutterError(code: "save_failed", message: "图片内容为空", details: nil)); return
      }
      authorizeAdd { granted in
        guard granted else {
          self.fail(result, "permission_denied", "未授予相册写入权限"); return
        }
        PHPhotoLibrary.shared().performChanges {
          PHAssetChangeRequest.creationRequestForAsset(from: image)
        } completionHandler: { ok, err in
          if ok {
            self.ok(result, "ph://saved")
          } else {
            self.fail(result, "save_failed", err?.localizedDescription ?? "保存失败")
          }
        }
      }
    case "saveVideo":
      guard let path = args["path"] as? String, FileManager.default.fileExists(atPath: path) else {
        result(FlutterError(code: "save_failed", message: "视频路径为空", details: nil)); return
      }
      authorizeAdd { granted in
        guard granted else {
          self.fail(result, "permission_denied", "未授予相册写入权限"); return
        }
        PHPhotoLibrary.shared().performChanges {
          PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: URL(fileURLWithPath: path))
        } completionHandler: { ok, err in
          if ok {
            self.ok(result, "ph://saved")
          } else {
            self.fail(result, "save_failed", err?.localizedDescription ?? "保存失败")
          }
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func authorizeAdd(_ done: @escaping (Bool) -> Void) {
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
      done(status == .authorized || status == .limited)
    }
  }

  // MARK: - browser / share

  private func browser(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "open":
      let raw = (call.arguments as? [String: Any])?["url"] as? String ?? ""
      guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https" else {
        result(false); return
      }
      DispatchQueue.main.async {
        UIApplication.shared.open(url, options: [:]) { result($0) }
      }
    case "initialLink":
      let link = coldStart
      coldStart = nil
      result(link)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func share(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard call.method == "shareText" else { result(FlutterMethodNotImplemented); return }
    let args = call.arguments as? [String: Any] ?? [:]
    let text = args["text"] as? String ?? ""
    guard !text.isEmpty else { result(false); return }
    DispatchQueue.main.async {
      guard let host = Self.topViewController() else { result(false); return }
      let vc = UIActivityViewController(activityItems: [text], applicationActivities: nil)
      vc.popoverPresentationController?.sourceView = host.view
      host.present(vc, animated: true) { result(true) }
    }
  }

  // MARK: - deep link

  func rememberColdStart(_ url: URL) { coldStart = url.absoluteString }

  func deliver(_ url: URL) {
    let link = url.absoluteString
    if let sink { sink(link) } else { pending.append(link) }
  }

  // MARK: - helpers

  private static func topViewController() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
    var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }

  private func ok(_ result: @escaping FlutterResult, _ value: Any?) {
    DispatchQueue.main.async { result(value) }
  }

  private func fail(_ result: @escaping FlutterResult, _ code: String, _ message: String) {
    DispatchQueue.main.async { result(FlutterError(code: code, message: message, details: nil)) }
  }
}

extension FrostedChannels: FlutterStreamHandler {
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    pending.forEach { events($0) }
    pending.removeAll()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }
}
```

> 注：代码里的两处排序不是洁癖，是 v1.1.4 那个「能看帖、不能回帖收藏」bug 的 iOS 等价物。如果联调时发现 iOS 登录后写接口报未登录，第一件事就是把 `allCookies` / `rawCookie` 的覆盖顺序打日志核对一遍，别去查签名。

### 3.4 与现有 Dart 契约的兼容性核对

| Dart 调用点 | 期望 | Swift 返回 |
|---|---|---|
| `cookie_vault.dart:87` | `Map<String,String>` | `[String:String]` ✓（走 `read`） |
| `login_page.dart:88` | `Map<String,String>`，取 `BDUSS`/`STOKEN`/`BAIDUZID` | ✓（走 `readRaw`，顺序必须对） |
| `media_saver.dart:34,53` | 非空 `String`，空则 `StateError` | `"ph://saved"` ✓（调用点只弹 toast，不解析） |
| `web_page.dart:83` | `bool` | ✓ |
| `routes.dart:435` | `bool` | ✓ |
| `shell.dart:73` | `String?`，消费一次 | ✓ |
| `shell.dart:52` | `Stream<String>` | ✓ |

**结论：`native_channels.dart` 不需要任何修改。**

---

## 4. iOS 工程配置

### 4.1 生成工程

```powershell
cd D:\coding\TiebaFrosted
flutter create --platforms=ios .
```

只新增 `ios/`，`lib/`、`pubspec.yaml` 不会被改动。首次 `flutter build ios` / `flutter run` 时 Flutter 才会生成 `Podfile` 并跑 `pod install`——**要固定最低版本，就在生成后改 `platform :ios, '15.0'`**。

### 4.2 Info.plist 逐键

| 键 | 值 | 原因 |
|---|---|---|
| `CFBundleDisplayName` | `TiebaFrosted` | 桌面名 |
| Bundle ID | `com.tiebafrosted.app`（Xcode 里的 `PRODUCT_BUNDLE_IDENTIFIER`，不是 Info.plist 字面量） | 与 Android `applicationId` 一致，App Store Connect 唯一 |
| `CFBundleURLTypes` | `tieba`、`com.baidu.tieba` | 对应 Android 的两条 intent-filter（`AndroidManifest.xml:34,41`） |
| `NSPhotoLibraryAddUsageDescription` | 「保存帖子里的图片和视频到相册」 | 无此串，保存相册直接崩 |
| `NSPhotoLibraryUsageDescription` | 「选择图片用于发帖」 | 发帖选图（PHPicker 多数情况不弹权限，但审核要求声明） |
| `UISupportedInterfaceOrientations` | 仅 `Portrait` | UI 按竖屏设计，Android 也未锁屏，iOS 必须显式锁 |
| `UISupportedInterfaceOrientations~ipad` | 设备族改成 `1` 时不需要 | 只出 iPhone 就别留 iPad 键 |
| `UIStatusBarStyle` | 不设，交给 Flutter | `prism_ui/lib/app.dart:110` 已用 `SystemChrome` 设置 |
| `NSAppTransportSecurity` | **不加** | 全仓请求都是 https（`api.dart:34-36`），图片 `//` 自动补 https；加了反而招审核 |

设备族：模板默认 `TARGETED_DEVICE_FAMILY = "1,2"`。没有 iPad 适配就改成 `1`，否则 App Store 会要求 iPad 截图，且 iPad 上布局会散。

### 4.3 签名与能力

| 项 | 配置 |
|---|---|
| Team | 个人/公司开发者账号（$99/年），Bundle ID 在后台注册 |
| 自动签名 | 本地开发开 Automatic；CI 用 App Store Connect API Key + `-allowProvisioningUpdates` |
| Entitlements | **不需要** Push、iCloud、Associated Domains（Universal Link 拿不到，见 §6.1） |
| 导出方式 | `flutter build ipa --export-method app-store` |

### 4.4 图标与启动图

- AppIcon 用现有自适应图标的前景层导出 1024×1024（**不能带 alpha 通道**，否则上传直接被拒）。
- LaunchScreen 用纯色 + 图标即可，和 Android 的 `launch_background.xml` 观感对齐；不要做渐变动画，启动图不支持。

---

## 5. Dart 侧改动清单

| 文件 | 改什么 | 必要性 | 估时 |
|---|---|---|---|
| `lib/data/updater.dart` | `updateInfoFromRelease` 增加 iOS 分支：不找 `.apk`；`downloadUrl` 回落 `pageUrl`；文案改「前往 TestFlight」 | **必须**（否则 iOS 上永远提示"下载 APK"） | 2 h |
| `lib/app.dart:70` | `_loadMonet` 加 `defaultTargetPlatform == TargetPlatform.android` 早退 | 建议（省一次异常，日志干净） | 0.5 h |
| `lib/main.dart:38-40` | `imageCache.maximumSizeBytes` iOS 降到 96 MB | 建议（iOS jetsam 比 Android 严格） | 0.5 h |
| `lib/data/image_cache.dart:25` | `normalizeTiebaImageUrl` 把 `http://` 一并升级 https | 建议（ATS 兜底，不依赖 plist 放行） | 0.5 h |
| `lib/app.dart:19` | `_FrostedScrollBehavior`：iOS 分支用 `BouncingScrollPhysics` | **产品决策**（保留 Clamping 则和系统手感不一致） | 1 h |
| `lib/ui/pages/settings_habit_page.dart:139` | iOS 隐藏「预测性返回手势」开关（Android 13+ 专属） | 建议（留着一个无效开关会误导用户） | 0.5 h |
| `lib/data/oksign_notifier.dart:23` | 可选：加 `DarwinInitializationSettings` + 通知权限 | 可选（不加则 iOS 无签到播报） | 3 h |
| `lib/ui/pages/about_page.dart` | 版本/更新区按平台显示不同入口 | 建议 | 1 h |
| `lib/data/native_channels.dart` | **不改** | — | 0 |

合计 **≤ 1 人日**。

---

## 6. 功能降级与替代

### 6.1 深链（最大的真实缺口）

| 入口 | Android | iOS |
|---|---|---|
| `tieba://...` | intent-filter 接住 | 可注册，能用 |
| `com.baidu.tieba://unidispatch/...` | 能接住（用户可选默认） | 可注册，但**系统只会唤起一个 App**，通常被官方客户端抢走 |
| `https://tieba.baidu.com/p/xxx` | intent-filter 接住 | **做不到**：Universal Link 要求 `tieba.baidu.com/.well-known/apple-app-site-association` 指向本 App，该文件由百度控制 |

替代方案（按优先级）：

1. 帖内/站内链接继续走 `parseTiebaLink`（`core/links.dart`）——不依赖系统，行为与 Android 完全一致。
2. 内置浏览器里拦截贴吧链接，命中就 `openTiebaUrl`（`web_page.dart` 已有 `onNavigationRequest`，加一个 `parseTiebaLink is! TiebaWebLink` 分支即可）。
3. 剪贴板兜底：iOS 不能静默读剪贴板，只能 `UIPasteboard.detectPatterns` + 用户点按确认；体验差，建议不做。
4. 将来若自有域名（如 `tiebafrosted.app`），可以给自家分享页做 Universal Link，但这对贴吧链接无解。

结论：**iOS 上"从网页点进 App"这条链路基本作废**，产品文案不要承诺。

### 6.2 其余差异

| 功能 | 处理 |
|---|---|
| 壁纸取色（Monet） | iOS 无对应 API，保持现有降级（默认贴吧蓝 / 预设色 / 色相循环） |
| 应用内更新 | 改为跳转 Release 页或 TestFlight；iOS 不允许自下载安装 |
| 通知栏签到进度 | 可选实现（前台横幅）；不做也不算功能缺失 |
| 后台定时签到 | 现状本来就没实现（`autoSign` 只是开关 + 文案），iOS 不需补；真要做只能用 `BGTaskScheduler`，系统不保证执行 |
| 返回键 | 换成侧滑返回（`CardPageRoute(dragBackEnabled: true)`）；v1.1.5 已对登录/网页/玻璃设置页单独关掉侧滑，iOS 同样生效，不需要额外处理 |
| 预测性返回手势 | Android 13+ 独有（`PredictiveBackEvent`），iOS 不派发该事件，代码自动空转；设置项隐藏即可 |
| 分享面板 | `UIActivityViewController`，行为等价 |
| 保存相册 | `PHPhotoLibrary`，首次弹权限，拒绝后需引导去设置 |

---

## 7. 风险与验证方法

### 7.1 渲染：液态玻璃 + Impeller（最高技术风险）

- Android 版在 `AndroidManifest.xml:58-60` 显式 `EnableImpeller = false`，走的是 Skia；**iOS 上 Impeller 是默认且推荐的渲染器**，本方案按 Impeller 验证，不依赖关闭它。
- `prism_ui/lib/liquid_glass_capture.dart` 里有大量 Impeller 专属分支（layer 缓存按尺寸、blur 缩放、ShaderMaskLayer 处理），说明这个库本来就按 Impeller 调过；但 iOS 的 Retina/ProMotion/宽色域路径没有生产验证。
- 验证方法：真机 `flutter run --profile`，开 DevTools 看 raster 时间；对比设置里「液态玻璃：关 / 标准 / 超高」三档的掉帧情况。iPhone SE 三代（4.7"、60 Hz）是最低基线。
- 兜底：设置页已有三档开关，必要时 iOS 默认降到「标准」或「关」。

### 7.2 内存

`main.dart:38-40` 把图片缓存上限设到 **160 MB**。Android 大堆能扛，iOS 的 jetsam 更早动手，尤其 iPhone 11/SE 这类 3–4 GB 机型。建议 iOS 降到 96 MB 并实测 4 小时信息流滚动。

### 7.3 审核

预期拒审理由：

- **5.2.1**：使用第三方（百度）服务与内容但未获授权；
- **4.1**：与官方贴吧 App 功能高度重合；
- 商标：App 名含「Tieba/贴吧」，上架需谨慎命名。

结论：**不要把 App Store 当主路径**。TestFlight 内测（内部测试员最多 100 人、免审核、构建 90 天过期）是唯一务实通道；自签名（AltStore/SideStore，需电脑侧助手）作为极客兜底。

### 7.4 账号风控

`core/device.dart:36-41` 的设备指纹硬编码为 `Pixel 8 / Google / Android 34 / 1080×2400`，且 `updateScreen` 从未被调用。**iOS 端必须继续上报这套 Android 指纹**——不要改成真实 iPhone 分辨率或 iOS UA，否则同一账号的指纹跳变，容易触发贴吧风控。这是"看起来该修但绝对不能修"的地方。

### 7.5 工程

- **本机是 Windows**，`flutter build ios` 不可用，必须有 macOS（借用 / 云 Mac / CI）。
- TestFlight 每次上传 build 号必须递增（`pubspec.yaml` 现在是 `1.1.5+13`，每次上传都要 +1）。
- iOS 与 Android 的数据（SQLite / SharedPreferences）互不相通，且目前没有导出功能，换机即丢；这是产品缺口，不是移植问题。

---

## 8. 分阶段计划

| 阶段 | 目标 | 主要任务 | 产出/验收 | 人日 |
|---|---|---|---|---|
| **P0 骨架** | 能在真机跑起来 | `flutter create --platforms=ios`；Bundle ID、签名、图标、锁竖屏、启动图；`flutter run` 进首页（不登录） | 真机上看到首页与底栏，主题/暗色正常 | 0.5–1 |
| **P1 原生通道** | 登录与核心系统能力 | Swift 4 通道 + EventChannel（共 5 个）；网登抓 Cookie（含域名覆盖顺序）；Cookie 粘贴登录 + `fillMissing` 补齐；注入/清除；保存图片/视频；分享；外链；冷/热启动深链 | 登录后 BDUSS 落库，杀进程重启仍在线；回帖与收藏不报未登录；保存图片进相册 | 1.5–2 |
| **P2 主流程回归** | 功能对齐 | 首页/进吧/帖子/楼中楼/消息/我的/搜索/历史逐页对照 Android；四档配色、暗色、字号 0.85–1.3；底栏玻璃三档；隐藏 Android 专属设置项 | 与 Android 同页截图并排无结构差异 | 2–3 |
| **P3 媒体与输入** | 内容生产链路 | 看图器、视频播放、发帖选图（PHPicker 9 张）、键盘遮挡、长按选择菜单 | 发一条带 3 图回复成功；输入框不被键盘盖住 | 1.5–2 |
| **P4 系统集成** | 平台细节 | 深链回归、分享面板、更新页平台分支、通知（可选）、安全区/状态栏/刘海、下拉刷新手感 | 冷启动带链接能直达帖子；分享可用 | 1–1.5 |
| **P5 打磨与分发** | 可内测 | 首帧/滚动/内存；玻璃档位实测；TestFlight 上传；内测反馈修复 | 首个构建出现在 TestFlight，测试员可装 | 2–3 |
| | | | **合计** | **9–12.5** |

关键路径：P0 → P1（通道不通用后面全卡）。P2 之后可以并行做美术/文案。

---

## 9. 验收清单

**基础**

- [ ] 冷启动进首页 < 2 s（iPhone 12 基线）
- [ ] 杀进程重启，登录态保留
- [ ] 深色/浅色/跟随系统三态切换无闪白
- [ ] 字号 0.85 / 1.0 / 1.3 三档下无截断、无溢出

**账号**

- [ ] 网页登录能抓到 BDUSS 并进入个人页
- [ ] 粘贴 Cookie 登录成功
- [ ] 多账号切换、退出登录后 WebView cookie 被清

**浏览**

- [ ] 进吧 → 帖子 → 楼中楼 → 倒序 全链路
- [ ] 图片查看器缩放/保存
- [ ] 视频播放与保存
- [ ] 搜索（帖子/吧/用户）

**内容生产**

- [ ] 发主题帖、回帖、带图（9 张上限）
- [ ] **回帖/收藏/关注不报「未登录」**（v1.1.4 修过的 cookie 顺序问题，重点回归）
- [ ] 点赞/收藏/关注
- [ ] 分享到系统面板

**系统**

- [ ] 状态栏图标颜色随明暗反转
- [ ] 底部安全区不遮挡 dock
- [ ] 侧滑返回可用且不与横向滑动切换动态页冲突
- [ ] 设置里看不到「预测性返回手势」（Android 专属项已隐藏）
- [ ] 深链：冷启动 `tieba://`、热启动 `com.baidu.tieba://` 都能跳
- [ ] 保存相册权限拒绝后有提示，不崩

**性能**

- [ ] 信息流快速滚动无持续掉帧（profile 模式 raster < 8 ms）
- [ ] 连续滚动 30 分钟内存稳定（不持续上涨）
- [ ] 液态玻璃三档可切，关档后无明显视觉断裂

---

## 10. CI / 分发

### 10.1 三条构建路径

| 路径 | 适用 | 说明 |
|---|---|---|
| 本地 Mac | 日常开发 | 最快，Xcode 直接调试 |
| 云 Mac（MacinCloud 等） | 无 Mac 时短期过渡 | 按小时计费，SSH + 远程桌面 |
| GitHub Actions `macos-latest` | 出包与回归 | 公开仓库额度通常够用；不适合调试 |

**纯 CI 只能当出包机，不能当开发环境。** P1 的原生联调（cookie 时序、相册权限、深链冷/热启动）全是「编译通过但行为不对」的问题，只能真机反复试：本地 Mac 改一版 10 秒热重载，纯 CI 一轮 push → 编译 → 上传 → TestFlight 装包要 10–15 分钟。同样的排错，纯 CI 大约把 P1 从 2 天拖到 5–7 天。

所以：**P0–P1 借机器或按小时租云 Mac，P2 之后交给 CI 出包**。若只能纯 CI，把 P1 工期按 7 天排，并接受「调试靠日志」。

### 10.2 Workflow 草案

```yaml
name: ios-testflight
on:
  workflow_dispatch:
  push:
    tags: ['v*']

jobs:
  build:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          channel: stable
      - run: flutter pub get
      - run: flutter test
      - name: Build IPA
        run: flutter build ipa --release --export-method app-store
        env:
          # 证书/描述文件走 secrets，或改用 App Store Connect API Key 自动签名
          KEYCHAIN_PASSWORD: ${{ secrets.KEYCHAIN_PASSWORD }}
      - name: Upload
        run: |
          xcrun altool --upload-app -f build/ios/ipa/*.ipa -t ios \
            --apiKey "${{ secrets.ASC_KEY_ID }}" --apiIssuer "${{ secrets.ASC_ISSUER_ID }}"
```

> 上传工具链在变化（`altool` 已逐步由 Transporter/fastlane 替代），落地时优先用 **fastlane `pilot`**，失败再退回 `altool`。示例省略了证书导入（`security import` + 临时 keychain）与 ExportOptions 配置，这两步是能出包的前提。

### 10.3 分发

1. **TestFlight 内部测试**（推荐）：App Store Connect 添加测试员邮箱，构建上传后 10–30 分钟可装，**免 App Review**，90 天过期需重发。
2. **外部测试**：需要 App Review，等于提前体验正式审核，不建议一开始就走。
3. **App Store**：见 §7.3，预期低，作为长期目标。
4. **自签名**：AltStore/SideStore，7 天（免费账号）或 1 年（付费账号）有效，用户门槛高。

---

## 11. 成本与周期

| 项 | 金额 | 备注 |
|---|---|---|
| Apple Developer Program | $99/年（约 ¥688） | 必须 |
| Mac | 借用 ¥0 / Mac mini ¥4,499 起 / 云 Mac ¥300–600/月 | 一次性或按月 |
| CI | 公开仓库通常 ¥0 | 私有仓库 macOS 分钟按 10 倍计费 |
| 人力 | 9–12.5 人日 | 熟悉本仓库的开发者 |

**排期建议**：2 周开发 + 1 周真机打磨与内测反馈，合计 3 周出首个可装版本。

---

## 12. 待确认

1. **Mac 从哪来？** 没有 macOS 的话，P0 就动不了；决定用借的机器、云 Mac 还是纯 CI。
2. **分发目标**：只做 TestFlight 内测，还是坚持冲 App Store（会显著增加文案改写与拒审返工）？
3. **滚动手感**：iOS 是否改成 `BouncingScrollPhysics`（更像系统），还是保持与 Android 一致的 Clamping？
4. **通知**：iOS 是否要补签到播报（+3 h），还是首版不做？
5. **iPad**：确认只做 iPhone（`TARGETED_DEVICE_FAMILY = 1`）？

---

## 附录 A：与 Android 的行为差异总表

| 行为 | Android | iOS | 是否需要处理 |
|---|---|---|---|
| 网页→App 跳转 | intent-filter 抢 https | 只能自定义 scheme | 接受降级 |
| 应用内更新 | 下载 APK 安装 | 跳发布页 | 必须改文案 |
| 壁纸取色 | Monet | 无 | 已降级 |
| 返回 | 系统返回键 | 侧滑手势 | 实测 |
| 预测性返回 | Android 13+ 跟手预览 | 系统不派发 | 隐藏开关 |
| 滚动惯性 | Clamping | 默认 Bouncing | 产品决策 |
| 通知 | 支持 | 可选 | 可选 |
| 保存相册 | MediaStore（Android 10+ 免权限） | PHPhotoLibrary（必弹权限） | 已覆盖 |
| 剪贴板读取 | 可后台读 | 必须用户点按 | 不做 |
| 设备指纹 | Pixel 8 / Android 34 | **保持同一套** | 不要改 |
| 数据库位置 | 应用私有目录 | 应用私有目录 | 无差异 |
| 图片缓存上限 | 160 MB | 建议 96 MB | 建议改 |

## 附录 B：本文核对过的依据

| 结论 | 依据 |
|---|---|
| 最低 iOS 15.0 | `D:\tools\flutter\packages\flutter_tools\templates\app\ios.tmpl\Runner.xcodeproj\project.pbxproj.tmpl:383` |
| 模板已是 UIScene 生命周期 | 同目录 `Runner\SceneDelegate.swift`、`Runner\AppDelegate.swift`（`FlutterImplicitEngineDelegate`） |
| `FlutterSceneDelegate` 会转发 URL 给插件 | 引擎 `FlutterSceneDelegate.mm:73-75` |
| WebView cookie 落在默认持久化 store | `webview_flutter_wkwebview-3.27.2/lib/src/webkit_webview_cookie_manager.dart:23` |
| `dynamic_color` 无 iOS 平台 | `packages/dynamic_color/pubspec.yaml`（仓库内联） |
| `prism_ui` 无原生代码、已有 iOS 字体/手势分支 | `prism_ui/CHANGELOG.md`、`lib/theme_data.dart:101`、`lib/drag_back.dart:84-96` |
| 通知仅 Android | `lib/data/oksign_notifier.dart:23-24` |
| 更新只认 APK | `lib/data/updater.dart:95` |
| 预测性返回是 Android 专属、iOS 空转 | `lib/ui/predictive_back.dart:57-80`（`PredictiveBackEvent`） |
| 贴吧 cookie 必须以 `keys.reversed()` 覆盖 | `MainActivity.kt:173-176`、`native_channels.dart:47`（`readTiebaCookies`） |
| 全局 Clamping 滚动 | `lib/app.dart:19-32` |
| 设备指纹硬编码 | `lib/core/device.dart:36-41` |
