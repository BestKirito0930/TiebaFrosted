# TiebaFrosted Windows 适配实施记录

> 方案本身见 [`TiebaFrosted-Windows移植方案.md`](./TiebaFrosted-Windows移植方案.md)（P0–P6 分阶段计划、插件选型、风险清单）。
> 本文只记**已经落地的东西、踩到的坑、怎么验证的、还差什么**。
>
> 基线：`windows` 分支（从 `ios` 分支 `29326a6` 拉出，工作区原有未提交改动一并带着），
> `pubspec.yaml` 1.4.0+23，Flutter 3.47.6 stable / Dart 3.13.5，
> 本机 VS 生成工具 2022 17.14.37 + Windows 10 SDK 10.0.26100.0。
> 最后核对时间：2026-12-06。

---

## 1. 一句话现状

`flutter build windows --debug/--release` 都过、`flutter run -d windows` 起得来：
窗口标题 `TiebaFrosted`、1280×720 默认尺寸、侧栏 + 双栏自动生效、列表有滚动条、鼠标能拖动滚动、
控制台**没有** `MissingPluginException`、SQLite 正常建库落盘；**网页登录用 WebView2 打通了**
（能读 HttpOnly 的 BDUSS / STOKEN、能注入、能清空，见 §4 的探针结论）。

桌面形态按窗口宽度切换：**宽 ≥ 600 → 平板（侧栏；≥ 720 再开双栏），宽 < 600 → 手机**
（底栏 + 手机版弹窗），最小窗口 380×560 就是一台手机的尺寸。
鼠标**右键 = 长按**（全应用统一接管）。

已完成：**P0 全部**、**P1 全部（Cookie / WebView）**、**P2 主体 + 快捷键**、**P4 保存 + 视频**、
**P5 通知 + 深链 + 更新检查**、**P6 MSIX 打包（自签，已用开发模式注册验证）**。
已知待修：`flutter_inappwebview_windows` 0.6.0 的退出 teardown 会在事件查看器里留一条崩溃记录（§3.9）。

---

## 2. 改动清单

### 2.1 平台工程（新增）

| 文件 | 内容 |
|---|---|
| `windows/`（整目录） | `flutter create --platforms=windows --project-name tieba_frosted .` 生成；`test/widget_test.dart` 模板文件已删（它引用的还是计数器示例） |
| `windows/runner/main.cpp` | 窗口标题 `tieba_frosted` → `TiebaFrosted`；窗口放进内层作用域；**不调 `CoUninitialize()`**（§3.9）；1280×720 保留（短边 720 ≥ 600、宽 1280 ≥ 720，正好落在「侧栏 + 双栏」的判定里） |
| `windows/runner/Runner.rc` | `CompanyName` → `ashshay`、`ProductName` → `TiebaFrosted`。这两个值决定 `path_provider` 的应用数据目录，实测落在 `%APPDATA%\ashshay\TiebaFrosted\` |
| `windows/runner/win32_window.cpp` | 新增 `WM_GETMINMAXINFO`：最小窗口 **760×640**（按当前显示器 DPI 缩放）。宽 720 以下主壳会退回手机底栏，桌面用起来割裂，所以把下限卡在双栏门槛之上 |
| `windows/CMakeLists.txt` | ① 探测 `atlbase.h`，缺了才把 `windows/atl_shim` 加进 include；② 全局 `/utf-8`（见 §3.2） |
| `windows/atl_shim/atlbase.h` | 最小 ATL 兼容层：`CW2A` / `CA2W`（见 §3.1） |
| `windows/.gitignore` | 模板自带，`ephemeral/` 等已被忽略 |

### 2.2 Dart 侧

| 文件 | 改了什么 | 为什么必须改 |
|---|---|---|
| `lib/core/platform.dart`（新） | `frostedIsDesktop` / `frostedIsAndroid`，按 `defaultTargetPlatform` 判 | 平台判定只有一处口径；用 `defaultTargetPlatform` 而不是 `dart:io` 的 `Platform`，widget 测试才不会因为跑在 Windows 上就变成桌面形态 |
| `lib/app.dart` | ① `ViewScope(isMobile: !frostedIsDesktop)`；② 桌面不再套 `_FrostedScrollBehavior`（沿用 `PrismApp` 外层 `BaseScrollBehavior`：`dragDevices` 含鼠标 + `Scrollbar.ambient`）；③ 转出 `frostedIsDesktop` | 原来硬编码 `isMobile: true`，弹窗、顶栏、导航全按手机走 |
| `lib/data/local_db.dart` | 新增 `databasePath()`：桌面 `sqfliteFfiInit()` + `databaseFactoryFfi` + `getApplicationSupportDirectory()` | `sqflite` 没有 Windows 实现；而且 FFI 工厂默认的 `getDatabasesPath()` 指向**当前工作目录**下的 `.dart_tool/...`，装好之后换个目录启动就是另一个空库 |
| `lib/data/native_channels.dart` | ① `hasNativeDeepLinkChannel`（仅 Android）；② `deepLinks()` / `consumeInitialDeepLink()` 按能力短路；③ `openInBrowser` 桌面走 `Process.run('explorer.exe' / 'open' / 'xdg-open')` | `frosted/deeplink` 通道不存在时，`EventChannel.receiveBroadcastStream()` 在 listen 阶段抛的 `MissingPluginException` 是**框架直接报未处理异常**，`handleError` 接不住（原来每次启动都刷一条） |
| `lib/data/media_saver.dart` | 桌面分支：图片写 `%USERPROFILE%\Pictures\TiebaFrosted\`、视频写 `...\Videos\TiebaFrosted\`，返回完整路径；`savedMessage()` 给桌面换文案；桌面分享抛可读提示 | Windows 没有 MediaStore / 相册，写通道只会抛 `MissingPluginException` |
| `lib/data/updater.dart` | `updateAssetExtensions(platform)` + `updateInfoFromRelease(..., platform:)`；Windows 依次认 `.msixbundle / .msix / .zip / .exe`；`_readableError()` | 原来只认 `.apk`，Windows 端会永远提示「下载 APK」；顺带把 `CERTIFICATE_VERIFY_FAILED`（新机器根证书懒加载 / 企业代理）翻成人话 |
| `lib/data/native_channels.dart`（P1 追加） | 新增 `_desktopCookieUrls` 和 `_desktopReadCookies` / `_desktopRawCookie` / `_desktopInjectCookies`；`readCookies` / `readRawCookie` / `injectCookies` / `clearCookies` 四个入口按平台分流到 WebView2 的 `CookieManager` | 桌面没有 `frosted/cookies` 通道。BDUSS / STOKEN 是 **HttpOnly**，`document.cookie` 读不到，只能走原生 cookie manager——这正是 `webview_windows` 用不了的原因（它只有 `clearCookies()`） |
| `lib/ui/webview/frosted_webview.dart`（新，P1） | 一层平台抽象：`FrostedWebView.create(callbacks:)` → `build(context)` / `load` / `reload` / `currentTitle`；Android/iOS 用 `webview_flutter`，Windows 用 `flutter_inappwebview` 的 `InAppWebView` | 两个页面共用的 6 个能力（进度、加载完成、URL 变化、标题、导航拦截、刷新），两套 API 的差异全部收在一个文件里 |
| `lib/ui/pages/login_page.dart` / `web_page.dart`（P1 追加） | `WebViewController` → `FrostedWebView`；抓 Cookie 的 8 次重试、催种 STOKEN 的第二次跳转、站外链接交给系统浏览器的拦截逻辑**原样保留** | 只换实现不换行为 |
| `lib/data/oksign_notifier.dart`（P5） | `supported` 加 Windows；`ensureReady` 按平台组装 `InitializationSettings`（Windows 用 `WindowsInitializationSettings`，AUMID `com.tiebafrosted.app` + 固定激活 GUID，并在 Dart 侧先校验 GUID 格式）；`requestPermission` 在 Windows 直接放行；签到通知改成「第一条 `show` 带 `WindowsProgressBar`，之后 `updateProgressBar` 原地刷」；通知 / 私信补 `WindowsNotificationDetails` | Windows 没有运行时通知权限；未打包 MSIX 时 `cancel` 不生效，反复 `show` 只会堆叠通知 |
| `OkSignNotifier.show(..., progress:)` + 三处调用点 | 签到进度以 `current/total` 传下来（Android 也用它显示进度条） | Android 侧顺带把 `showProgress` 接上了 |
| `packages/prism_ui/lib/adaptive.dart`（桌面形态） | `usesNavigationRail` 改成**平台相关**：桌面看**窗口宽度**（≥ 600 出侧栏），手机 / 平板仍看**短边** | 桌面是「拉宽变平板、拉窄变手机」，而手机横屏（915×412）不能因此变成平板 |
| `lib/app.dart`（桌面形态） | `ViewScope.isMobile = !桌面 || 宽度 < 600`；桌面套一层 `RightClickLongPress` | 桌面拉窄到手机宽度时，弹窗 / 顶栏也要走手机口径；手机 / 平板始终是手机口径的弹窗 |
| `lib/ui/right_click_long_press.dart`（新） | 根节点接住鼠标右键，往命中位置**合成一次触摸按下**（超过 `kLongPressTimeout` 后发 `PointerCancelEvent`） | 「所有移动端长按」一处搞定：`onLongPress` 三十多处（含 prism_ui 的底栏切号、侧栏、菜单），逐处加 `onSecondaryTap` 既改一堆文件也会漏；只按 `onTap` 的控件不会被右键误触发 |
| `windows/runner/win32_window.cpp`（改） | 最小窗口从 760×640 降到 **380×560** | 原来的下限让「缩到手机比例」根本做不到 |
| `lib/data/native_channels.dart`（P5 深链） | 桌面 `consumeInitialDeepLink` / `deepLinks` 改走 `app_links` 的 `getInitialLink()` / `uriLinkStream` | 桌面没有 `frosted/deeplink` 通道；Android 分支不动 |
| `windows/runner/main.cpp`（P5 深链） | 开头 `SendAppLinkToInstance()`（单实例 + 把链接转给已运行实例）；`RegisterUrlScheme("tieba")` / `("com.baidu.tieba")` 写 HKCU 并指向当前 exe；**有 MSIX 包身份时跳过写注册表**（交给清单声明） | app_links 的 Windows 实现靠 `WM_COPYDATA` 投递，不做单实例就会开出第二个窗口；免安装版没有 MSIX 清单，只能自己注册协议 |
| `tool/make_windows_icon.py`（新）+ `windows/runner/resources/app_icon.ico` | 用 Android 自适应图标的两层（背景 432 + 前景 432）按安全区规则重新合成，裁成圆角方形，导出 16–256 十个尺寸的 ico，并顺手产一张 1024 png 给 MSIX 用 | 之前是 Flutter 模板的默认图标；192 的旧成品直接放大到 256 会糊 |
| `pubspec.yaml` 的 `msix_config` + `dist/*.msix` | display_name / identity_name `com.tiebafrosted.app` / msix_version / logo_path / `protocol_activation: tieba, com.baidu.tieba` / `install_certificate: false` | MSIX 才有包身份：通知的 `cancel`、`getActiveNotifications`、协议激活都靠它 |
| `lib/ui/desktop_shortcuts.dart`（新，P2） | 全局快捷键：Esc / Alt+← / 浏览器后退 = 返回上一页；Ctrl+R = 刷新当前主标签页；Ctrl+1…4 = 切主标签。输入框聚焦时不抢键 | 桌面关掉了侧滑返回，得有键盘返回；用 `HardwareKeyboard` 全局 handler 而不是 `Shortcuts`——列表项是手势不是按钮，点完不一定有焦点 |
| `lib/ui/shell.dart`（P2） | 订阅 `DesktopShortcutBus`：按序号切标签、刷新当前标签（复用双击底栏那套） | 快捷键在顶层，切标签只有主壳知道怎么做 |
| `lib/app.dart`（P2） | 加 `navigatorKey`（返回要用）、桌面套上 `DesktopShortcuts` | — |
| `windows/runner/CMakeLists.txt` | 给 runner 加 `app_links` 的头文件目录 | 要用 `SendAppLinkToInstance()` 就得能 include 它的 C API 头 |
| `lib/main.dart` | `main()` → `main(List<String> args)` | 引擎把命令行塞进 `main` 的入口参数（app_links 也依赖命令行拿初始链接） |
| `video_player_win` 依赖 + `lib/ui/pages/video_page.dart` | 加依赖（自带 `dartPluginClass` 注册，代码零改动）；桌面加「用系统播放器打开」兜底按钮 | `video_player` 没有 Windows 实现；Media Foundation 缺解码器时（HLS / HEVC）给一条可用出路 |
| `lib/ui/nav.dart` | `pushPage` / `openDetail` 的 `dragBack` 由 `bool` 改 `bool?`，默认值 = `!frostedIsDesktop` | 鼠标左键横拖（拖选文字、拖着看长图）会被当成侧滑返回 |
| `lib/ui/share.dart`（新） | `shareOrCopyText()`：通道返回 false 就复制到剪贴板并提示 | 桌面没有 `ACTION_SEND` |
| `lib/ui/official_client.dart` | `hasOfficialClient`，桌面隐藏「用官方客户端」两个按钮 | Windows 没有贴吧官方 PC 客户端，点了只弹「未安装」 |
| `lib/ui/pages/settings_habit_page.dart` | 「预测性返回手势」只在 Android 显示 | Android 13+ 系统能力，桌面没有系统返回键 |
| `lib/ui/pages/image_viewer_page.dart` / `video_page.dart` | 保存成功文案走 `MediaSaver.savedMessage()`：桌面显示真实目录 | 「已保存到系统相册」在桌面上不成立 |
| `lib/ui/routes.dart` / `lib/ui/pages/thread_page.dart` | 分享动作改走 `shareOrCopyText` | 同上 |

### 2.3 平台通道守卫（P0 的两条硬伤）

| 位置 | 处置 |
|---|---|
| `packages/prism_ui/lib/haptics.dart`（新，已 export） | `Haptics.lightImpact / mediumImpact / heavyImpact / selectionClick / vibrate`：非 Android/iOS 直接 return，其余平台再兜一层 `catchError` |
| 全仓 `HapticFeedback.*` → `Haptics.*` | 20 个文件、48 处（其中 `prism_ui` 里 7 处：`adaptive_shell` / `navigation_dock` / `popup` / `scroll`）；用完后 12 个文件里的 `package:flutter/services.dart` 变成无用 import，已一并删掉 |
| `packages/prism_ui/lib/app.dart` | `SystemChrome.setSystemUIOverlayStyle` 现在只在 Android/iOS 调用。它在 `_themeOf()` 里**每次 build 都跑**，Windows 上每次都会抛 `MissingPluginException` |

### 2.4 测试与工具

| 文件 | 内容 |
|---|---|
| `test/desktop_layout_test.dart`（新，8 个用例） | 桌面形态判定；1280×720 侧栏 + 双栏 + `ViewScope.isMobile == false`；900×600 仍桌面；700×500 退回底栏单栏；桌面用 `BaseScrollBehavior`（`dragDevices` 含 mouse、`showScrollbar == true`）；412×915 手机口径不变；手机滚动行为不变；平板（android + 大屏）弹窗口径不变 |
| `test/updater_test.dart`（+3 个用例） | Windows 认 MSIX 且优先于 zip；Windows 只有 APK 时退回 Release 页；Android 仍只认 APK |
| `tool/webview_probe.dart`（新，P1） | 真机探针：用 `FrostedWebView` 打开百度登录页 → 断言加载完成 / 标题 / Cookie 读写清空 / `readRawCookie` 顺序；`--dart-define=PROBE_HOLD=true` 留窗验关窗行为，`PROBE_UNMOUNT=true` 先卸平台视图再验 |
| `tool/notify_probe.dart`（新，P5） | 真机探针：Windows 通知初始化 + 发一条带进度条的通知 + `updateProgressBar`，并打印 AUMID 注册结果 |
| `tool/video_probe.dart`（新，P4） | 真机探针：用 `video_player_win` 播一段网络视频，断言 initialize 成功且播放位置真的往前走 |
| `tool/db_inspect.py`（新） | 只读检查桌面库里的登录凭据是否齐全（不打印任何密钥，只看长度），用于确认「网页登录抓到了 BDUSS + STOKEN + tbs」 |
| `test/right_click_long_press_test.dart`（新，6 个用例） | **右键点一下**就触发一次 `onLongPress` 且不触发 `onTap`；按住也能触发；右键拖动不触发；右键后按左键取消挂起的按压；左键不受影响；手机口径不接管 |
| `tool/right_click_probe.dart`（新） | 真机探针：用系统级 `SendInput`（PowerShell `mouse_event`）发**真实**右键，验证「点一下 / 按住 / 左键」三种行为——widget 测试塞的是合成事件，和真实鼠标输入不是一回事 |
| `test/desktop_shortcuts_test.dart`（新，6 个用例） | Esc 返回、Alt+← 返回、Ctrl+1…4 派发切标签、Ctrl+R 派发刷新、输入框里 Esc 不抢键、手机口径不接管 |
| `packages/flutter_inappwebview_android_stub/`（新） | `flutter_inappwebview_android` 的空壳替代（见 §3.10），Android 侧不编译它的 Gradle |

桌面用例靠 `debugDefaultTargetPlatformOverride` 切平台，**必须在测试体结束前还原**（`_withPlatform()` 统一用 `try/finally` 包住），否则 `debugAssertAllFoundationVarsUnset` 会判定这个测试脏。

---

## 3. 踩到的坑（症状 → 根因 → 处置）

### 3.1 缺 ATL：`C1083: atlbase.h` + `C3861: CW2A`

`flutter_local_notifications_windows` 的 `src/plugin.cpp` 里 `#include <atlbase.h>`，并用了 3 处 `CW2A(x, CP_UTF8)`。
本机 VS 生成工具**没装 ATL 组件**（`VC\Tools\MSVC\14.44.35207\atlmfc\` 不存在），于是整个 Windows 构建直接失败。

处置：`windows/atl_shim/atlbase.h` 实现 `CW2A` / `CA2W`（`operator const char*` / `operator const wchar_t*`，小串栈缓冲、大串退堆），
`windows/CMakeLists.txt` 先探测真 ATL（`VCToolsInstallDir` 或 `find_path`），**装了 ATL 就完全不使用 shim**，只留一条 CMake warning。

> 更彻底的做法是在 VS Installer 里装「C++ ATL for latest v143 build tools」，装完 shim 自动失效。
> 上游哪天用到别的 ATL 符号，shim 会明确编译失败——那时就装组件，不要继续往 shim 里加东西。

### 3.2 C4819：中文注释把 /WX 变成编译错误

模板给 runner 和插件都开了 `/W4 /WX`。源码是 UTF-8 无 BOM，MSVC 按系统代码页（936）解析，
一遇到只在 UTF-8 里合法的字节就报 C4819，再被 `/WX` 升级成 error。

处置：`windows/CMakeLists.txt` 里 `add_compile_options("/utf-8")`（全局，插件一起受益）。

### 3.3 SQLite：`sqflite` 没有 Windows 实现，且 FFI 默认路径在工作目录

- `sqflite` 的 platforms 只有 android / ios / macos，Windows 上 `openDatabase` 直接 `MissingPluginException`，
  而 `main.dart` 是在 `runApp` **之前** `await LocalDb.open()`，所以不修的话窗口根本起不来。
- 换成 `sqflite_common_ffi` 后，它的 `getDatabasesPath()` 返回**当前工作目录**下的
  `.dart_tool/sqflite_common_ffi/databases`——只适合跑测试。

处置：`LocalDb.databasePath()` 桌面分支 `sqfliteFfiInit()` + `databaseFactory = databaseFactoryFfi`
+ `getApplicationSupportDirectory()`。实测生成 `%APPDATA%\ashshay\TiebaFrosted\tieba_frosted.db`（94 KB，六张表齐全）。

`sqlite3` 3.5.2 的 build hook（native assets）在本机 Flutter 3.47.6 上是**默认生效**的，
Release 产物里能看到 `sqlite3.dll`（1.7 MB）随包，不需要额外装 `sqlite3_flutter_libs`（它也 EOL 了）。

### 3.4 监听不存在的 EventChannel 会变成「未处理异常」

`EventChannel.receiveBroadcastStream()` 的 `onListen` 把 `MissingPluginException` 交给
`FlutterError.reportError`，而不是塞进 stream 的 error——所以现有那句
`.handleError((Object _) {})` 根本接不住，每次启动都刷一条。

处置：`NativeChannels.hasNativeDeepLinkChannel`（仅 Android）短路，iOS 与桌面都返回空流。
（注意 iOS 分支其实也没有这个通道，这一条顺手把 iOS 的老毛病一起修了。）

### 3.5 `HapticFeedback` / `SystemChrome` 在 Windows 是 `NotImplemented`

引擎 `flutter/shell/platform/windows/platform_handler.cc` 只实现剪贴板、`SystemSound.play`、
`System.exitApplication`、`initializationComplete`，其余落到 `result->NotImplemented()`。
而且 `HapticFeedback.*` 是 fire-and-forget，异常只会在控制台变成未处理异步异常，调用点接不到。
处置见 §2.3。

### 3.6 平台判定别用 `dart:io` 的 `Platform`

widget 测试里 `Platform.isWindows` 是**真机事实**（这台测试机就是 Windows），
用它判平台会让「手机模式不变量」这类用例在不同机器上跑出不同形态。
改用 `defaultTargetPlatform`（测试里默认 android，`debugDefaultTargetPlatformOverride` 可控）。

### 3.7 窗口最小尺寸要按 DPI 缩放

`WM_GETMINMAXINFO` 的 `ptMinTrackSize` 是**物理像素**，本机 175% 缩放下直接写 760 会得到一个只有 434 逻辑宽的窗口。
处置：`GetDpiForWindow(hwnd) / 96.0` 缩放后再写。

### 3.8 这台机器截不到 Flutter 的 GPU 画面

`CopyFromScreen` 与 `PrintWindow(PW_RENDERFULLCONTENT)` 都只能拿到窗口边框、内容区一片白
（Flutter 走 Impeller/OpenGL，内容不在 GDI 面上），`_flutter.screenshot` 也返回
`Could not capture image screenshot`。

处置：改用 **VM service 的 `ext.flutter.debugDumpApp`** 做结构断言（本文第 4 节的所有运行时结论都来自它）。
需要真截图时，`flutter screenshot --type=skia` 只能拿 `.skp`；**桌面视觉验收建议人工看一眼**，或在 CI 里用 widget 测试兜住。

### 3.9 关窗时 `flutter_inappwebview_windows` 0.6.0 会在 coremessaging.dll 里炸一次

症状（事件查看器 → Windows 日志 → 应用程序）：

```
Faulting application name: tieba_frosted.exe
Faulting module name: coremessaging.dll
Exception code: 0xc0000005
```

实测范围比预想的大：**只要插件被注册，哪怕整个进程从没开过 WebView**，关窗时也会触发；
开着登录页关窗同样触发（`PROBE_HOLD` 与 `PROBE_UNMOUNT` 两种都试过，卸掉平台视图也没用）。

排查与结论：

| 试过 | 结果 |
|---|---|
| 卸下平台视图再关窗 | 照样崩 → 不是「平台视图还挂着」的问题 |
| 把 `FlutterWindow` 放进内层作用域、`CoUninitialize()` 挪到窗口析构之后 | 照样崩（偏移都没变，`0x16e2a`） |
| **完全不调 `CoUninitialize()`** | **进程退出码从 `0xC0000005` 变成 `0`**（用户不可见、无「已停止工作」弹窗），但事件查看器里仍会留一条 APPCRASH 记录 |
| 收尾改成 `::ExitProcess()` | 没用，崩在引擎卸载插件那一步，早于 winMain 返回 |
| `flutter_inappwebview_windows` `0.7.0-beta.3` | **编译不过**：它要求更新的 `flutter_inappwebview_platform_interface`（1.4.x beta 线），与伞包 `flutter_inappwebview` 6.1.5 的 `^1.3.0` 对不上；而且一旦 lock 到 1.4.x，0.6.0 也整片报错 |

现状：**保留 0.6.0 + 不调 `CoUninitialize()`**。退出码 0、无弹窗、SQLite 数据完整（下次启动照常打开），
代价是每次退出在事件查看器里多一条记录。真正修掉只有两条路：

1. 把 `flutter_inappwebview_windows` 的 C++ 侧 vendor 进 `packages/` 改 teardown（约 1–2 人日，要能吃透 `webview_environment` / `in_app_webview_manager` 的析构顺序）；
2. 自写一个最小 WebView2 插件（方案文档里的备选，2–3 人日，好处是 Android 零影响、可控）。

> 另外 lockfile 里把 `flutter_inappwebview_platform_interface` **钉在 1.3.0+1**：不钉的话
> 一次 `pub upgrade` 把它带到 1.4.x，`flutter_inappwebview_windows` 0.6.0 就编译不过了。

**用户数据目录也别走自定义环境**：WebView2 默认把 cookie / 缓存写在自己 exe 旁边
（`<exe>.WebView2\EBWebView`），装进 `C:\Program Files` 之后不可写、登录页会白屏。
第一版试的是 `WebViewEnvironment.create(userDataFolder: …)` + `InAppWebView(webViewEnvironment:)`，
目录确实指到了 `%LOCALAPPDATA%\TiebaFrosted\WebView2`，**但退出崩溃从「只记日志」升级成真正的
`0xC0000005` 进程崩溃**。最终改成在 runner 里设 WebView2 官方支持的环境变量：

```cpp
// windows/runner/main.cpp
::CreateDirectoryW(base_dir.c_str(), nullptr);
::CreateDirectoryW(user_data_dir.c_str(), nullptr);
::SetEnvironmentVariableW(L"WEBVIEW2_USER_DATA_FOLDER", user_data_dir.c_str());
```

WebView 与 CookieManager 都走默认环境，天然是同一套 cookie；实测解压即用的 Release 包
退出码 0、exe 旁边不再生成 profile 目录。

### 3.10 `flutter_inappwebview_android` 1.1.3 与 AGP 9.1 不兼容

加完依赖后 `flutter build apk` 直接失败（配置阶段，和代码无关）：

```
A problem occurred evaluating project ':flutter_inappwebview_android'.
> `getDefaultProguardFile('proguard-android.txt')` is no longer supported since it includes `-dontoptimize`
```

插件 1.1.3 的 `android/build.gradle` 还是老写法（`proguard-android.txt` + `lintOptions`），
而本工程用的是 AGP **9.1.0**（`compileSdk = 37`），这几条都已被移除。

处置：Android 侧本来就只用 `webview_flutter`，于是把 `flutter_inappwebview_android` 用
`dependency_overrides` 顶成本地空壳 `packages/flutter_inappwebview_android_stub`（没有 `android/`
目录、只有一个空 `dartPluginClass`）。Android 构建不再评估那份 Gradle 脚本，
Windows / iOS 的实现不受影响。上游升到 AGP 9 兼容版之后删掉空壳即可。

---

## 4. 验证方式与结果

```powershell
cd D:\coding\TiebaFrosted
$env:Path = "D:\tools\flutter\bin;" + $env:Path
flutter analyze --no-fatal-infos          # No issues found!
flutter test                              # 324 个用例全过
cd packages\prism_ui; flutter test; cd ..  # 357 个用例全过（含打了补丁的 popup / scroll / navigation_dock）
flutter build windows --debug             # √ build\windows\x64\runner\Debug\tieba_frosted.exe
flutter build windows --release           # √ build\windows\x64\runner\Release\tieba_frosted.exe
flutter build apk --debug                 # √ build\app\outputs\flutter-apk\app-debug.apk（空壳顶掉 inappwebview 的 android 实现后）
flutter run -d windows                    # 起得来，控制台无异常
flutter run -d windows -t tool/webview_probe.dart   # WebView2 / Cookie 探针
```

WebView2 与 Cookie 探针（`PROBE_HOLD=true`，日志原样摘录）：

```
[WEBVIEW-PROBE] progress 66%
[WEBVIEW-PROBE] onPageFinished: https://passport.baidu.com/v2/?login&u=
[WEBVIEW-PROBE] title: 登录百度账号
[WEBVIEW-PROBE] cookies before: 10 个，键=[BAIDUID, BAIDUID_BFESS, ppfuid, pplogid, Hm_lvt_…, HMACCOUNT, HOSUPPORT]
[WEBVIEW-PROBE] raw cookie (225 字符): ppfuid=…; BAIDUID=…; BAIDUID_BFESS=…
[WEBVIEW-PROBE] reload: ok
[WEBVIEW-PROBE] inject+read back: true
[WEBVIEW-PROBE] probe cookie in raw: true
[WEBVIEW-PROBE] clear: true
[WEBVIEW-PROBE] RESULT: PASS
```

结论：WebView2 平台视图起得来、登录页能加载完（标题拿到「登录百度账号」）、
**HttpOnly 的 BAIDUID 那一批都能读出来**、`injectCookies` / `clearCookies` / `reload` 都生效，
`readRawCookie` 里刚注入的 cookie 也能查到 —— 登录链路（抓 Cookie → `loginWithCookieString`）的底座通了。

**真机登录实测（2026-12-06）**：网页登录走通，库里的账号记录 `bduss_len=192 / stoken_len=64 / tbs_len=26`
→ `AccountRecord.canWrite` 为真，说明抓到的是一整套可写凭据（不只是能看帖的那半套）。

Windows 通知探针（`flutter run -d windows -t tool/notify_probe.dart`）：

```
[NOTIFY-PROBE] initialize: true
[NOTIFY-PROBE] platform impl: FlutterLocalNotificationsWindows
[NOTIFY-PROBE] show: ok（体感应为一条带 30% 进度条的静音通知）
[NOTIFY-PROBE] updateProgressBar: NotificationUpdateResult.success
[NOTIFY-PROBE] getActiveNotifications: 0 条（无 MSIX 包身份时应为 0）
[NOTIFY-PROBE] RESULT: PASS
```

AUMID 注册表也确认写进去了：`HKCU\Software\Classes\AppUserModelId\com.tiebafrosted.app` 的
`DisplayName = TiebaFrosted`。`updateProgressBar` 返回 `success` 意味着「签到进度原地刷新」这条路
在未打包 MSIX 时也能用，不必依赖 `cancel`。

视频探针（`flutter run -d windows -t tool/video_probe.dart`）：

```
[VIDEO-PROBE] url: https://media.w3.org/2010/05/sintel/trailer.mp4
[VIDEO-PROBE] initialize ok: 854×480 dur=52209ms
[VIDEO-PROBE] position after 1.5s: 1316ms isPlaying=true
[VIDEO-PROBE] RESULT: PASS
```

说明 `video_player_win`（Media Foundation）在本机能正常解 mp4 并推进播放位置。

深链 / 单实例（真机）：

| 项 | 结果 |
|---|---|
| 协议注册 | `HKCU\Software\Classes\tieba\shell\open\command` = `"<exe>" "%1"`，`com.baidu.tieba` 同 |
| 热启动（程序已开，点 `tieba://open?tid=…`） | 进程数保持 **1**（新实例转发后退出），`debugDumpApp` 里出现 `ThreadPage` —— 真的跳到了帖子 |
| 冷启动（没有实例，直接 `exe "tieba://…"`） | 窗口正常起来、退出码 0；`app_links` 的初始链接要求「exe + 一条链接」，命令行参数改造已就位 |

窗口缩放（真机 + `debugDumpApp`）：

| 窗口（逻辑尺寸） | 侧栏 | 底栏 | 双栏 |
|---|---|---|---|
| 1266×683 | 有 | 无 | 有 |
| 970×683 | 有 | 无 | 有 |
| 506×863 | 无 | **有**（`FloatingNavigationBar`） | 无 |

断点（widget 测试逐条断言）：宽 ≥ 600 → 侧栏（平板口径），≥ 720 → 再开双栏；
宽 < 600 → 手机布局（底栏 + 手机版弹窗）；手机 / 平板仍按短边判，横屏手机不变形。

MSIX（自签证书）：
| 项 | 结果 |
|---|---|
| 出包 | `dart run msix:create --certificate-path … --certificate-password …` → `build\windows\x64\runner\Release\tieba_frosted.msix`（19.1 MB） |
| 清单 | `Identity Name=com.tiebafrosted.app Version=1.4.0.0 Publisher=CN=TiebaFrosted Dev x64`；`internetClient` + `runFullTrust`；`windows.protocol` 声明了 `tieba` 与 `com.baidu.tieba`；自带 VC++ 运行库 |
| 直接装签名包 | `Add-AppxPackage` 失败 0x800B0109「根证书必须是受信任的证书」——把自签证书放进 `LocalMachine\TrustedPeople` 需要管理员，本机没做 |
| 开发模式注册 | `Add-AppxPackage -Register build\msix\unpacked\AppxManifest.xml` 成功（`AllowDevelopmentWithoutDevLicense=1`），拿到包身份 `com.tiebafrosted.app_1.4.0.0_x64__ftaqt9z4mqx96` |
| 打包版启动 | 从注册目录启动正常，窗口标题 `TiebaFrosted` |
| 打包版协议激活 | 程序开着时点 `tieba://…`：进程数保持 1，说明系统按清单激活了打包版、runner 又把链接转给了已运行实例 |

> 打包后 runner 不再写 HKCU 协议（`HasPackageIdentity()` 判断），卸载时清单里的协议声明会自动清理。

右键 = 长按（**真机**，`tool/right_click_probe.dart` + PowerShell `mouse_event` 发真实输入）：

```
--- quick right click (80ms) ---   → [RIGHTCLICK-PROBE] LONGPRESS
--- hold right (800ms) ---         → [RIGHTCLICK-PROBE] LONGPRESS
--- left click ---                 → [RIGHTCLICK-PROBE] TAP
```

> 第一版把「右键」做成了「必须按满 500ms」，真机实测**快速点一下什么都不发生**——桌面用户是
> 「点」出来的菜单，不会按住不放。现在按下就开始计时、松手不取消，菜单在 `kLongPressTimeout`
> （500ms）后弹出；右键拖动、右键后改按左键都会取消。

运行时结构断言（`flutter run` 给的 VM service URL；只列关键几行）：

| 断言 | 证据（`debugDumpApp` 里的行） |
|---|---|
| 双栏生效 | `TwoPaneScaffold(...)` + `_DetailPlaceholder(...)` |
| 侧栏生效 | `NavigationSidebar(...)` + `_SidebarButton-[<'首页'>] / <'动态'> / <'消息'> / <'我的'>` |
| 桌面滚动行为 | `ScrollConfiguration(behavior: BaseScrollBehavior)`，**没有** `_FrostedScrollBehavior`；`Scrollbar` → `_AppScrollbar` |
| 手机滚动行为未被换掉 | 桌面形态下无 `_FrostedScrollBehavior`；412×915 用例里仍是自带行为 + `ClampingScrollPhysics` |
| 渲染后端 | `Using the Impeller rendering backend (OpenGLESSDF)` |
| 最小窗口 | `SetWindowPos(400×300)` 后窗口停在 760×640（逻辑 746×603），侧栏与双栏都还在 |
| 数据库落盘 | `%APPDATA%\ashshay\TiebaFrosted\tieba_frosted.db` 生成，`shared_preferences.json` 同目录 |

---

## 5. 换机器要准备什么

| 项 | 说明 |
|---|---|
| VS 生成工具 2022 + Windows 10/11 SDK | `flutter doctor` 的 Windows 一项要过 |
| ATL 组件（可选） | 不装也能构建（走 `windows/atl_shim`）；装了 shim 自动不参与 |
| WebView2 Runtime | **必需**（登录页与内置浏览器）。本机 158.0.4370.61；Win11 自带，Win10 需 Evergreen |
| `nuget.exe` 在 PATH | `flutter_inappwebview_windows` 构建期要拉 `Microsoft.Web.WebView2` + WIL。本机放在 `D:\tools\nuget\nuget.exe`，构建前 `$env:Path += ";D:\tools\nuget"` |
| sqlite3 | 不用管：build hook 会自动把 `sqlite3.dll` 打进 bundle |
| MSIX 安装 | 自签包要么把 `build\msix\dev-cert.cer` 放进「受信任人」/`LocalMachine\TrustedPeople`（要管理员），要么用开发模式注册：`Add-AppxPackage -Register build\msix\unpacked\AppxManifest.xml`（需 `AllowDevelopmentWithoutDevLicense=1`） |

---

## 6. 还差什么（按关键路径排）

1. **插件退出崩溃（P1 遗留，发布前必修）**：`flutter_inappwebview_windows` 0.6.0 的 teardown 会在
   事件查看器里留 APPCRASH（§3.9）。两条路：vendor 改 C++，或自写最小 WebView2 插件。
2. **写操作真机回归**：网页登录已实测成功、凭据齐全（见 §4），但还没在这个窗口里真正回一次帖 /
   收藏一次，确认服务端不判「未登录」（重点回归 `readRawCookie` 的宽域 / host-only 顺序）。
3. **正式签名证书**：现在只有自签（`CN=TiebaFrosted Dev`）。正式分发要 OV/EV 证书或 Azure Artifact
   Signing；自签要么让用户手动把证书放进「受信任人」，要么走开发模式注册（`Add-AppxPackage -Register`）。
4. **CI 出包**：把 `msix:create` + 证书 secrets 接进 GitHub Actions（Windows runner）。
5. **长按菜单的口径**：右键现在等价于长按，但「右键点空白处弹系统菜单」没做（桌面惯例）；
   要不要给帖子卡片补一层右键上下文菜单（复制链接 / 收藏 / 屏蔽作者）是可选项。
6. **视频格式**：本机 mp4 已实测能播；如果贴吧大量用 HLS / HEVC，再上 `media_kit`（多 ~30 MB DLL + LGPL 声明）。
7. **DPI**：本机 175% 下正常，125% / 150% 未逐一验。

---

## 7. 验收清单状态（摘）

- [x] 冷启动能进首页；控制台没有 `MissingPluginException`
- [x] 1280×720：侧栏 + 双栏，右栏占位文案正常
- [x] 窗口缩到最小：仍是侧栏 + 双栏（下限卡在 760×640）
- [x] 列表有滚动条；滚轮与鼠标拖动都能滚
- [x] 杀进程重启登录态保留（数据在 `%APPDATA%\ashshay\TiebaFrosted`）
- [x] 设置里看不到「预测性返回手势」
- [x] 写操作的提示框里没有「用官方客户端」
- [x] 保存图片 / 视频落到 `图片|视频\TiebaFrosted`，提示里给出真实目录
- [x] 更新检查在 Windows 上认 MSIX / 免安装 zip，证书错误有可读文案
- [x] WebView2 能加载百度登录页，HttpOnly Cookie 可读、可注入、可清空（探针 PASS）
- [x] 网页登录真机走通，库里凭据齐全（bduss / stoken / tbs 全有 → 可写）
- [x] Windows 通知可发、进度条可原地更新（探针 PASS，AUMID 已注册）
- [x] 深链热启动能跳到帖子、进程数保持 1；`tieba://` 已注册，冷启动可带参启动
- [x] 视频能播（`video_player_win` 探针 PASS，854×480 mp4）
- [x] 窗口拉窄到 < 600 → 手机布局（底栏 + 手机弹窗），拉宽 → 平板布局（侧栏，≥720 双栏）
- [x] 鼠标右键 = 长按（全应用统一接管；**右键点一下就出菜单**，真机 SendInput 验过；6 个用例覆盖）
- [x] 快捷键：Esc / Alt+← 返回、Ctrl+R 刷新当前标签、Ctrl+1…4 切标签（6 个用例覆盖）
- [x] exe / 窗口 / 任务栏图标都是 Android 那套（由自适应图标两层合成，16–256 十个尺寸）
- [x] MSIX 出包 + 开发模式注册运行 + 打包版协议激活
- [x] `flutter build apk` 仍然通过（inappwebview 的 android 实现已被空壳顶掉）
- [ ] 回帖 / 收藏 / 关注不报「未登录」（凭据已齐，待真机点一次）
- [ ] 关窗不再在事件查看器里留 APPCRASH（插件 teardown，§3.9）
- [ ] 正式证书签名（现在只有自签，装包需要受信任根证书）
- [ ] 125% / 150% DPI 缩放下布局不散（本机 175% 下正常，其余档位未逐一验）
