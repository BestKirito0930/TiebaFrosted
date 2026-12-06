# TiebaFrosted Windows PC 移植方案

> 基线：`pubspec.yaml` 1.3.3+22，git HEAD `d9d64b3`（**工作区有未提交改动**：`lib/app.dart`、`lib/main.dart`、`lib/background.dart`、`lib/data/{api,local_db,oksign_notifier,proto_codec,repo,settings}.dart`、`android/app/src/main/AndroidManifest.xml` 等，落地前先确认这些改动是否要一起带走）。
> 对象：TiebaFrosted（Flutter 客户端），不是 `TiebaLite`（Kotlin/Compose 原版）。
> 规模（实测非空行）：`lib/` 109 文件 / 39,301 行（`lib/ui` 75 / 23,800，`lib/data` 23 / 13,511，`lib/core` 8 / 1,537，根目录 3 / 453）；`test/` 38 文件 / 10,122 行；`tool/` 3 / 295；`packages/prism_ui/lib` 149 / 43,965；`packages/dynamic_color/lib` 1 / 24；Android 原生 `MainActivity.kt` 424 行 + `BackgroundTasks.kt` 285 行。
> 环境：Flutter 3.47.6 stable（2026-10-01）、Dart 3.13.5；引擎源码在 `D:\tools\flutter\engine\src` 可直接核对。
> 可信度说明：Dart / prism_ui / 引擎侧结论均来自本机源码核对；插件结论来自 pub.dev 页面与插件源码；**C++ 代码是设计稿，本机未编译验证**。

---

## 0. 一页结论

| 项 | 结论 |
|---|---|
| 要不要重写 | **不要**。`flutter create --platforms=windows .` 加一个目标即可；协议层（`proto_codec` / `api` / `signer` / `cuid` / `im_proto`）是纯 Dart，一行不动 |
| 和 iOS 方案最大的不同 | iOS 是「原生重写 1 个 Swift 文件、插件零替换」；**Windows 是「换 4 个插件 + 桌面形态改造」，原生 C++ 只需要改 `main.cpp` 一个文件**（约 15 行） |
| 必须换/加的插件 | WebView（`webview_flutter` 无 Windows）、视频（`video_player` 无 Windows）、SQLite（`sqflite` 无 Windows）、通知（Android-only 门禁要开 Windows 分支） |
| 三个「看起来没事、其实会炸」的坑 | ① **`HapticFeedback.*` 在 Windows 上抛 `MissingPluginException`**（全仓 41 处调用，引擎 `platform_handler.cc:454-518` 只实现剪贴板/系统音/退出）；② **`prism_ui/lib/app.dart:110` 的 `SystemChrome.setSystemUIOverlayStyle` 每次 build 都调**，Windows 同样抛异常；③ `sqflite_common_ffi` 默认把库写在**当前工作目录**的 `.dart_tool/` 下 |
| Dart 改动量 | 约 **18 个文件**（含 2 个 prism_ui 补丁），合计 **≤ 3.5 人日** |
| 硬前置 | **本机已全部具备**：`flutter doctor` 显示 Visual Studio 生成工具 2022 17.14.37 + Windows 10 SDK 10.0.26100.0，`windows` 设备在线，`enable-windows-desktop` 已开。P0 今天就能开工 |
| 版本钉死 | 2026-11/12 发布的一批桌面插件要求 Flutter ≥3.50 / Dart ^3.14，**3.47.6 装不上**：`window_manager` 用 **0.6.0**（不是 0.7.x）、`tray_manager` 用 **0.8.3**、`launch_at_startup` 用 **0.5.1** |
| 工期 | P0–P6 约 **15–21 人日**；含联调缓冲按 **3–4 周** 排 |
| 最大功能缺口 | **后台定时签到 / 后台通知检查**：Windows 没有 JobScheduler 也没有无头 FlutterEngine，应用关掉就不跑。降级为「前台定时器 + 可选 schtasks 拉起」（§7.1） |
| 最大技术风险 | ① WebView2 的 Cookie 读取（决定登录能不能打通，§3.1）② Windows **默认开 Impeller**（§8.1）③ MSIX 包身份决定通知 `cancel` 是否生效（§3.4） |
| 最大分发风险 | 无商店审核（GitHub Release 直发），但**未签名 exe 会被 SmartScreen 拦**，且 EV 证书自 2024 年起不再绕过 SmartScreen（§11.2） |
| 桌面形态结论 | 默认窗口 1280×720 时，`usesNavigationRail`（短边 720 ≥ 600）与 `canShowTwoPane`（宽 1280 ≥ 720）**都会为真** → 侧栏 + 双栏自动生效；但 `app.dart:225` 硬编码 `ViewScope(isMobile: true)`，不改的话 sheet / 顶栏 / 导航全按手机走（§6.1） |

---

## 1. 现状盘点

### 1.1 分层与规模

| 层 | 文件 | 非空行 | Windows 相关性 |
|---|---|---|---|
| `lib/ui/` | 75 | 23,800 | 依赖 `prism_ui`（纯 Dart + 3 个 shader，无原生代码）；`predictive_back.dart` 是 Android 专属 |
| `lib/data/` | 23 | 13,511 | 7 个文件碰平台：`native_channels` / `oksign_notifier` / `updater` / `local_db` / `media_saver` / `auto_sign_scheduler` / `notice_center` |
| `lib/core/` | 8 | 1,537 | 纯 Dart（签名、CUID、ProtoWire、链接解析、IM 加密、表情映射） |
| `lib/*.dart` | 3 | 453 | `app.dart` 的 `ViewScope(isMobile: true)` 与 `_FrostedScrollBehavior`；`main.dart` 导出后台入口；`background.dart` 无头入口 |
| `packages/prism_ui/lib` | 149 | 43,965 | 已有完整 Windows 分支（字体、键盘、滚动、tooltip、拖拽 slop）；**但有 2 处平台通道调用会在 Windows 抛异常**（§1.2） |
| `test/` | 38 | 10,122 | 与平台无关，`flutter test` 在 Windows 上可直接跑 |

协议层不需要任何移植，这是本方案成立的前提。

### 1.2 平台耦合点（全量）

| 位置 | 内容 | Windows 处理 |
|---|---|---|
| `lib/data/native_channels.dart:7-13` | 6 个 MethodChannel + 1 个 EventChannel（`cookies` / `media` / `browser` / `share` / `official` / `scheduler` / `deeplink`） | **需要改**：加 `Platform.isWindows` 分支（§4.2）。iOS 方案里「一行不改」在 Windows 不成立 |
| `android/.../MainActivity.kt`（424 行） | 上述通道的 Kotlin 实现 | 大部分**不需要 C++ 等价物**：cookie 走 inappwebview、媒体/浏览器/分享走纯 Dart（§4.1） |
| `android/.../BackgroundTasks.kt`（285 行） | JobScheduler + AlarmManager + 无头引擎 + 开机恢复 | **不移植**，改为前台定时器 + 可选 schtasks（§7.1） |
| `lib/background.dart:43-100` | `frostedBackgroundMain`（`frosted/background` 通道取任务） | Windows 无无头引擎入口；保留导出（`main.dart:17-18`）无害，但不会被调用 |
| `lib/data/local_db.dart:302-375` | `getDatabasesPath()` + `openDatabase`（`sqflite`） | **必须改**：换 `sqflite_common_ffi` + 应用数据目录（§3.3） |
| `lib/data/oksign_notifier.dart:95-96` | `supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android` | **必须改**：加 Windows 分支 + `WindowsInitializationSettings`（§3.4） |
| `lib/data/updater.dart:88-105` | 只认 `.apk` 附件 | **必须改**：Windows 找 `.msix` / `.exe` / `.zip`，否则永远提示「下载 APK」 |
| `lib/data/media_saver.dart:37-73` | `NativeChannels.saveImage` / `saveVideo` / `shareImage` | **必须改**：Windows 写「图片/视频」已知文件夹 + 打开文件夹（§4.4） |
| `lib/data/auto_sign_scheduler.dart:126-136` | `NativeChannels.syncAutoSignSchedule` | Windows 返回 false（无原生闹钟）；前台定时器逻辑（`:138-158`）原样可用 |
| `lib/data/notice_center.dart:443` | `NativeChannels.syncNoticeCheckSchedule` | 同上，返回 false；`Timer`（`:472`）原样可用 |
| **全仓 41 处 `HapticFeedback.*`** | `shell.dart:305`、`post_tile.dart`（5 处）、`image_viewer_page.dart`（4 处）、`forum_page.dart`（5 处）、`thread_card.dart`（3 处）等 | **必须改**：Windows 引擎不实现 `HapticFeedback.vibrate` → `MissingPluginException`。包一层守卫或桌面直接跳过（§5） |
| **`packages/prism_ui/lib/app.dart:110`** | `SystemChrome.setSystemUIOverlayStyle(...)`，在 `_themeOf()` 里**每次 build 都调**，未 await 未 catch | **必须改**：Windows 抛 `MissingPluginException`，会持续刷未处理异步异常。prism_ui 是内联的，直接打补丁（§5） |
| `lib/app.dart:79-93` | `DynamicColorPlugin.getSystemSeeds()` | Windows 插件**只实现 `getAccentColor`**，不实现 `getCorePalette` → `OptionalMethodChannel` 返回 null → 回落默认贴吧蓝。可顺手把 Windows 强调色接上（§5） |
| `lib/app.dart:220-227` | `ViewScope(size: …, isMobile: true)` | **必须改**（§6.1） |
| `lib/app.dart:22-35` | `_FrostedScrollBehavior`（Clamping + 关 overscroll） | **建议改**：桌面换 prism_ui 的 `BaseScrollBehavior`（鼠标拖动 + ambient 滚动条，§6.2） |
| `lib/ui/predictive_back.dart` | Android 13+ `PredictiveBackEvent` | Windows 不派发，代码空转；设置项必须隐藏 |
| `lib/ui/pages/settings_habit_page.dart:170-177` | 「预测性返回手势」开关 | Windows 隐藏 |
| `lib/ui/pages/login_page.dart:44-104` | `WebViewController` + `readTiebaCookies()` 重试 8 次 | 换 WebView 实现，**抓 Cookie 的时序逻辑可原样保留**（§3.1） |
| `lib/ui/pages/web_page.dart:44-72` | `WebViewController` + `NavigationDelegate(onNavigationRequest)` | 同上；注意 `webview_windows` **没有导航拦截 API**，`shouldOverrideUrlLoading` 只有 inappwebview 有（§3.1） |
| `lib/ui/pages/video_page.dart:40-65` | `VideoPlayerController.networkUrl` + `httpHeaders` | 加 `video_player_win` 后 API 不变（§3.2） |
| `lib/ui/pages/reply_page.dart:111-124` | `ImagePicker().pickMultiImage(limit:)` | `image_picker_windows` 已存在，代码不用改（限制见 §3.5） |
| `lib/ui/nav.dart:6-27` / `prism_ui/drag_back.dart:79-91` | 卡片路由侧滑返回 | **桌面建议关掉**（鼠标左键拖动会误触返回，§6.2） |
| `lib/ui/routes.dart:460-498` | `openTiebaUrl` / `openExternalUrl` | 逻辑不变；`openInBrowser` 换实现 |
| `lib/ui/official_client.dart:42-45` | 跳官方客户端 | Windows 无官方 PC 客户端 → `hasOfficialTieba()` 恒 false，写操作提示里的「用官方客户端」按钮要隐藏 |
| `android/.../AndroidManifest.xml:42-62` | 三组 intent-filter（`tieba://`、`com.baidu.tieba://unidispatch`、`https://tieba.baidu.com`） | 前两条可用 `app_links` + MSIX/注册表；**https 那条在 Windows 上做不到**（要百度域名托管 `app_uri_handler_hosts`） |
| `android/.../AndroidManifest.xml:95-100` | `EnableImpeller` | Windows 走引擎默认（**默认开**，§8.1） |
| `lib/core/device.dart:36-41` | 设备指纹硬编码 `Pixel 8 / Google / Android 34 / 1080×2400` | **绝对不要改**（§8.6） |

其余 80 余个文件（页面、组件、主题、缓存、数据库、IM）**零改动**。

### 1.3 已经「为桌面准备好」的部分（核对过的证据）

- **`prism_ui` 没有一行原生代码**，只有 Dart + 3 个 fragment shader（`packages/prism_ui/pubspec.yaml` 的 `flutter: shaders:`）。
- **shader 已经是双后端写法**：三个 `.frag` 全部用 `FlutterFragCoord()` 而不是裸 `gl_FragCoord`（Impeller 下不会重写 `gl_FragCoord`），`crystal_glass.frag:7-8` 注释明确写着「runs natively on both Impeller and Skia（SkRuntimeEffect 1024-byte uniform cap）」。**这比 iOS 方案里假设的风险低得多**。
- **字体**：`prism_ui/lib/font.dart:8-14` 为 Windows 映射 `Microsoft YaHei UI` / `Microsoft JhengHei UI` / `Yu Gothic UI` / `Malgun Gothic`；`theme_data.dart:106` 系统字体 `Segoe UI`。
- **布局**：`prism_ui/lib/adaptive.dart:8-23` 已有 `tabletMinShortestSide = 600` / `twoPaneMinWidth = 720` / `mediaMaxWidth = 720`；`adaptive_shell.dart:92-94` 按 `usesNavigationRail` 在底栏与侧栏之间切换；`view_scope.dart:3-18` 预留了 `windowControls`（给无边框标题栏留位）。
- **键盘**：`prism_ui/lib/keyboard.dart:6-9` 已区分 macOS 的 `meta` 与其它平台的 `control`；另有 `focus_keyboard.dart` / `focus_arrow_keys.dart` / `focus_traversal.dart` 一整套桌面焦点工具。
- **滚动**：`scroll_behavior.dart:9-16` 明确把 Windows 归为非触控平台（显示滚动条、关 overscroll 指示器）；`:28-35` 的 `dragDevices` 已包含 `mouse`。
- **拖拽**：`drag_back.dart:84-90` 桌面走 `computePanSlop`。
- **文本与提示**：`text_selection_controls.dart:17-33` 桌面用指针选择控件；`tooltip.dart:58-65` 桌面启用 tooltip。
- **动态取色**：`packages/dynamic_color/windows/dynamic_color_plugin.cpp` 有完整 C++ 实现（注册表 `AccentColorMenu` → DWM `DwmGetColorizationParameters` → `ColorizationColor` 三级回退），只是**只实现 `getAccentColor`，没实现 `getCorePalette`**。
- **图片缓存代码本来就考虑过 Windows**：`image_cache.dart:403` 的注释「Windows 上 rename 覆盖偶发冲突，先删旧文件再改名」。
- **本机工具链齐备**：`flutter doctor` 全绿（除 Chrome），`impellerc.exe` 已在 `bin/cache/artifacts/engine/windows-x64/`。

---

## 2. 方案选型

### 2.1 三个选项

| 方案 | 工作量 | 复用 | 代价 |
|---|---|---|---|
| **A. 复用 Flutter，加 Windows 目标** | 3–4 周 | 协议、签名、缓存、主题、全部页面、prism_ui | 仍是 Flutter 引擎（包体 ~80 MB、内存占用高于原生） |
| B. C++/WinUI 3 重写 | 4–7 个月 | 只能复用设计稿 | `proto_codec`（80 KB）+ `api`（56 KB）+ 签名/UA/版本号经验值全部重写，风控细节重调 |
| C. WebView2 套壳 | 1–2 周 | 无 | 贴吧网页版功能残缺，登录态、发帖、图片、IM 全废 |

**选 A。** B 的成本不是线性的：协议层里塞满了字段偏移、签名顺序、UA/版本号组合的经验值，重写等于把过去几个月的逆向成果再赌一次。C 不成立。

### 2.2 为什么是「加目标」而不是「新建工程」

`flutter create --platforms=windows .` 只生成 `windows/` 目录，不动 `lib/`、不动 `pubspec.yaml` 的 dependencies。当前 `pubspec.lock` 里 `image_picker` 1.2.4、`path_provider` 2.1.6、`shared_preferences` 2.5.6、`package_info_plus` 8.3.1 都自带 Windows 实现，**不需要替换**。需要新增的依赖见 §3.6。

唯一要注意的是 `compileSdk = 37` + desugaring（`android/app/build.gradle.kts`）是 Android 专属约束，与 Windows 无关，移植时别误删。

### 2.3 Windows 与 iOS 移植的关键差异

| 维度 | iOS | Windows |
|---|---|---|
| 原生代码量 | 1 个 Swift 文件 ~380 行 | **1 处 `main.cpp` 改动 ~15 行**，其余用 Dart |
| 插件替换 | 0 个 | **4 个**（WebView / 视频 / SQLite / 通知门禁） |
| 桌面形态改造 | 无（锁竖屏） | **必须做**（窗口、双栏、鼠标键盘、滚动条） |
| 平台通道异常 | 无 | **2 类必须加守卫**（HapticFeedback / SystemChrome） |
| 后台任务 | 无（现状本来就没有） | 无（但 Android 有，Windows 要给降级方案） |
| 分发 | TestFlight / 审核风险高 | GitHub Release 直发 + MSIX/签名 |
| 渲染器 | Impeller（默认） | Impeller（**默认**，引擎源码已确认） |

---

## 3. 依赖矩阵（逐个核对 Windows 可用性）

| 依赖 | 当前锁定版本 | Windows 支持 | 处置 |
|---|---|---|---|
| `webview_flutter` | 4.14.1 | ❌（platforms 只有 ios / macos / android） | **换** → §3.1 |
| `video_player` | 2.14.1 | ❌（ios / web / macos / android） | **加** `video_player_win` → §3.2 |
| `sqflite` | 2.4.6 | ❌（ios / macos / android） | **换** `sqflite_common_ffi` → §3.3 |
| `flutter_local_notifications` | 23.0.3 | ✅（`flutter_local_notifications_windows` 4.0.1，2026-11-11 发布） | 开 Windows 分支 → §3.4 |
| `image_picker` | 1.2.4 | ✅（`image_picker_windows` 0.2.2） | 不改（限制见 §3.5） |
| `path_provider` | 2.1.6 | ✅（`path_provider_windows` 2.3.0） | 不改 |
| `shared_preferences` | 2.5.6 | ✅（`shared_preferences_windows` 2.4.1） | 不改 |
| `package_info_plus` | 8.3.1 | ✅（读版本资源） | 不改 |
| `dio` / `provider` / `crypto` / `path` | — | ✅ 纯 Dart | 不改 |
| `dynamic_color`（内联） | 2.1.0 | ✅ 有 `windows/` C++ 实现 | 不改（可选接强调色） |
| `prism_ui`（内联） | 0.1.2 | ✅ 纯 Dart + shader | **打 2 处补丁**（§5） |

### 3.1 WebView（**最关键，决定登录能不能打通**）

登录链路依赖三件事：① 能加载 `wappass.baidu.com` 登录页；② 登录后能**按 URL 读 Cookie**（含 HttpOnly 的 BDUSS）；③ 能注入 Cookie 到 WebView 罐里（`cookie_vault.dart:95-98`）。

| 方案 | Cookie 读 | Cookie 写 | 导航拦截 | 成熟度 | 结论 |
|---|---|---|---|---|---|
| `webview_windows` 0.4.0（2024-02-17） | ❌ **只有 `clearCookies()`**（底层 DevTools `Network.clearBrowserCookies`），无 get/set | ❌ | ❌ 没有 `NavigationStarting` / `WebResourceRequested`，只有 url / loadingState / historyChanged 等流 | 仓库最后提交 2025-06-26、113 open issue，事实上停更；BSD-3 | **不可用**：拿不到 BDUSS，且 `web_page.dart` 的「站外链接交给系统浏览器」逻辑做不了 |
| `flutter_inappwebview` 6.1.5 + `flutter_inappwebview_windows` 0.6.0 | ✅ `WindowsCookieManager.getCookies({required WebUri url})` / `getCookie` | ✅ `setCookie({url,name,value,path,domain,expiresDate,isSecure,isHttpOnly,sameSite})` / `deleteCookie` / `deleteCookies` / `deleteAllCookies` | ✅ `add_NavigationStarting` / `add_WebResourceRequested` | **已发布的 windows 包是 2024-10-08 的 0.6.0**，但 master 上有一串未发布的 Windows 修复（关闭时挂载 WebView 导致引擎 teardown 崩溃 #2957、读屏/Tab 导航不可用 #2953、MSVC 18 兼容 #2936、VS 2026 干净构建 #2959）；仓库 229 open issue；Apache-2.0 | **主选** |
| 自写 C++ WebView2 插件（`windows/frosted_webview/`） | ✅ 直接用 `ICoreWebView2CookieManager` | ✅ | ✅ | 需自己写 ~400–600 行 C++ + CMake + 平台视图 | **备选**（决策门见下） |

**决策门（P1 第一天就要验）**：`flutter_inappwebview` 作为依赖会被打进 Android APK。必须确认：① Android 侧 `webview_flutter` 与 `flutter_inappwebview_android` 共存不冲突；② APK 体积增量可接受；③ Windows 上「关窗时挂着 WebView」不崩（对应 #2957，0.6.0 未修）。若任一不通过 → 改走自写 C++ 插件，**Android 完全零影响**，代价 +2–3 人日。

WebView2 运行时与构建要求（两种方案都要面对）：

- **运行时**：`getWebViewVersion()` 返回 null 即未装；Win11 自带，Win10 需 Evergreen Runtime（bootstrapper ~2 MB，或 Standalone Installer）。Fixed Version 随包分发 **>250 MB**，且 Win10 + Fixed Version 120+ 未打包时要给目录加 `icacls ... /grant *S-1-15-2-2:(OI)(CI)(RX)`，只在明确要求「离线可装」时才值得。
- **构建期**：两个插件都用 NuGet 拉 `Microsoft.Web.WebView2` + WIL，**`nuget.exe` 必须在 PATH 里**（`webview_windows` 的 README 直接写了「fallback might not work in China」）。`WebView2Loader.dll` 必须随包（静态链接或对应架构 DLL）。
- **渲染方式**：WebView2 没有离屏 API，`webview_windows` 靠 `Windows.Graphics.Capture` 合成；`flutter_inappwebview_windows` 用平台视图。**这决定登录页「转动验证码」拖拽的手感与帧率**，必须在 P1 实测（现有代码已对登录页/内置浏览器关掉侧滑返回：`routes.dart:406-415`，这条约束在 Windows 同样成立）。
- **降级**：WebView2 装不上时，登录退化为「粘贴 Cookie」（`login_page.dart` 的 `_mode == 1` 分支已存在），功能不缺失。
- **不要试图读系统浏览器的 Cookie**：Windows 没有官方 API；Chrome 127 起在 DPAPI 之上加了 App-Bound Encryption（绑定应用身份，别的进程解密会失败），`package:win32` 虽有 `CryptUnprotectData` 但 cookie 库还被浏览器占用，`document.cookie` 读不到 HttpOnly。**不现实，只能当调试手段。**

### 3.2 视频播放

加 `video_player_win` 3.3.2（2026-11-22 发布，BSD-3），**`video_page.dart` 的代码不用改**（它用的是 `video_player` 的 `VideoPlayerController.networkUrl` + `httpHeaders`）。

限制（来自插件 README，必须写进验收）：

- 基于 Windows **Media Foundation**，只用系统预装解码器（等价于「WMP 能播的就能播」）；**明确不支持 HLS（`.m3u8`）**；AV1 要装 AV1 扩展，HEVC 要装 Store 的 HEVC Video Extensions，其它格式要装 K-Lite（约 18 MB）。
- 构建踩坑：报 `MSB3073` 时需要**以管理员身份**跑 `flutter build windows`。
- **HLS 兜底方案**：如果贴吧视频确实是 HLS，改用 `media_kit`（1.2.6 + `media_kit_libs_windows_video` 1.0.11）：README 支持列表明确含 `hls` 与 `hevc`，硬解走 ANGLE + Direct3D 11，失败回退 CPU 软解。代价是构建期联网下载 libmpv dev 包（11 MB 7z）+ ANGLE，最终 bundle `libmpv-2.dll` 与 6 个 ANGLE DLL；**libmpv 是 LGPL/GPL 许可**——本项目是 GPL-3.0，兼容，但必须写进 `THIRD-PARTY-NOTICES.md`。
- 无论哪条路，播放失败都要给可读提示（现在只有「视频播放失败」+ `cleanError(e)`）。

### 3.3 SQLite

```yaml
dependencies:
  sqflite_common_ffi: ^2.4.7   # 依赖 sqlite3 >=3.1.2 <5.0.0
  sqlite3: ^3.9.2              # 3.x 用 build hooks 打包原生库
```

- `sqlite3` 3.x 通过 build hooks 自动把 SQLite 打进应用，**预编译覆盖 Windows `x64 / x86 / aarch64`**，Windows 上「nothing to copy」；`sqlite3_flutter_libs` 已 EOL（`0.6.0+eol` 什么都不做），不要用。
- **坑 1**：`sqflite_common_ffi` 的默认 `getDatabasesPath()` 返回**当前工作目录下的 `.dart_tool/sqflite_common_ffi/databases`**，正式应用必须自己拼路径：

```dart
static Future<LocalDb> open() async {
  final String path;
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await getApplicationSupportDirectory();   // RoamingAppData\<Company>\<Product>
    await dir.create(recursive: true);
    path = p.join(dir.path, 'tieba_frosted.db');
  } else {
    path = p.join(await getDatabasesPath(), 'tieba_frosted.db');
  }
  final db = await openDatabase(path, version: 2, onCreate: …, onUpgrade: …);
  return LocalDb._(db);
}
```

- **坑 2**：FFI 工厂把数据库调用放在**独立 isolate** 里，widget 测试要用 `databaseFactoryFfiNoIsolate`。本项目 38 个测试全部走 `LocalDb.inMemory()`，理论上不受影响，但新增桌面测试时要注意。
- **坑 3**：`sqlite3` 3.x 在 native assets 加载失败时会**静默回退到系统 SQLite**（dart-lang/sdk#65182）。装机后要确认用的确实是打包的那份库（可在启动日志里打一次 `sqlite3.version`）。
- 可选：`hooks.user_defines.sqlite3.source: system` + `name: windows: winsqlite3` 改用系统库（省体积，但依赖系统版本）。
- 迁移注意：Android 的库在应用私有目录，Windows 是新库，**账号/屏蔽/历史/草稿/IM 消息都不互通**（现状也没有导出功能，这是产品缺口不是移植问题）。

### 3.4 本地通知

`flutter_local_notifications_windows` 4.0.1（2026-11-11）是 FFI + C++/WinRT Toast 实现，能力与限制：

- ✅ 支持 `show`、点击回调 `payload`、图标（`iconPath`）、`WindowsNotificationDetails`、**进度条**（`WindowsProgressBar` + `updateProgressBar`）、actions（≤5）、inputs（≤5）、scenario、header、images、rows、raw XML、`zonedSchedule`。
- ❌ **不支持周期通知**：`periodicallyShow` / `periodicallyShowWithDuration` 直接抛 `UnsupportedError`（本项目没用这两个 API，安全）。
- ⚠️ **`cancel` 与 `getActiveNotifications` 需要包身份（MSIX）**：未打包时 `cancel` 什么都不做、`getActiveNotifications` 返回空。本项目的 `okSignNotifier.cancel()`（`oksign_notifier.dart:241-248`）与签到进度「原地刷新」依赖同一 id 反复 `show`——未打包时进度通知会**堆叠**而不是刷新。**结论：要么走 MSIX 分发，要么改用 `WindowsProgressBar` + `updateProgressBar` 做进度更新（不依赖 cancel）。**
- ✅ **AUMID 不用自己注册**：插件自己写注册表（`HKCU\Software\Classes\AppUserModelId\<aumid>` 的 `DisplayName` / `IconUri` / `CustomActivator={guid}` + `HKCU\Software\Microsoft\Windows\CurrentVersion\PushNotifications\Backup\<aumid>`）并 `CoRegisterClassObject` 注册激活回调；MSIX 打包时 AUMID 来自包身份、`groupName` 被忽略（插件提供 `MsixUtils.hasPackageIdentity()`）。
- ⚠️ **两个会崩的初始化参数**：`WindowsInitializationSettings(appName, appUserModelId, guid, {iconPath, groupName})` —— `guid` 格式非法会抛 `ArgumentError`（C++ 侧会崩，**Dart 侧必须先校验**）；`groupName` 必须是 1–64 个 UTF-16 码元且不含 NUL，否则 `initialize` 抛 `ArgumentError`。
- ⚠️ Windows 实现里 **actionId 也会被赋成 payload**（`_onDidReceiveNotificationResponse`），`NoticeNotificationPayload.tryParse` 解析时要能容忍多出来的字段（现有实现是 `jsonDecode` + 取字段，OK）。

Dart 侧改动（`oksign_notifier.dart`）：

```dart
static bool get supported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
     defaultTargetPlatform == TargetPlatform.windows);
```

`ensureReady` 里按平台组装 `InitializationSettings`（Android 用现有 `AndroidInitializationSettings('ic_stat_oksign')`，Windows 用 `WindowsInitializationSettings`），`show` 的 `NotificationDetails` 同样按平台分支（Windows 用 `WindowsNotificationDetails`，签到进度改用 `WindowsProgressBar`）。

### 3.5 其余依赖的 Windows 细节

- **`image_picker_windows` 0.2.2**：`ImageSource.camera` 不支持（除非设 `cameraDelegate`）；`pickImage` 的 `maxWidth` / `maxHeight` / `imageQuality` 不支持；`pickVideo` 的 `maxDuration` 不支持。`reply_page.dart:117` 只用了 `pickMultiImage(limit:)`，**安全**；但发帖页若以后加压缩参数要注意。
- **`path_provider_windows` 2.3.0**：`getApplicationSupportPath()` = `RoamingAppData\<CompanyName>\<ProductName>`，**取自 `windows/runner/Runner.rc` 的 VERSIONINFO**（缺 ProductName 时用 exe 名）。这决定 SQLite / 缓存 / shared_preferences 落在哪，改 `Runner.rc` 时要一起看。
- **`shared_preferences_windows` 2.4.1**：存在 application support 目录下的 `shared_preferences.json`（**不是注册表**），可用 `SharedPreferencesWindowsOptions.fileName` 改名。
- **`updater.dart:220` 的 `HttpClient`**：Windows 上是 BoringSSL + CryptoAPI 链校验，根证书取自 Windows 证书库。已知坑：新机器上 Windows 懒加载根证书会导致 `CERTIFICATE_VERIFY_FAILED`（dart-lang/sdk#52266）；企业 MITM 代理的根证书必须已进 Windows 证书库，否则要 `SecurityContext.setTrustedCertificates` / `badCertificateCallback` / `--root-certs-file`。**更新检查失败要给出可读文案，不能只吞异常。**

### 3.6 需要新增的依赖（注意版本钉死）

| 包 | 用哪个版本 | 用途 | 必须？ |
|---|---|---|---|
| `flutter_inappwebview` | 6.1.5（+ `flutter_inappwebview_windows` 0.6.0） | Windows WebView + CookieManager | 是（或自写 C++ 插件） |
| `video_player_win` | 3.3.2 | Media Foundation 视频 | 是 |
| `sqflite_common_ffi` + `sqlite3` | 2.4.7 / 3.9.2 | 桌面 SQLite | 是 |
| `app_links` | 7.2.2 | 深链（Windows 实现在主包内，`AppLinksPluginCApi`） | 是 |
| `share_plus` | 13.3.1 | 系统分享面板（Windows 走 `DataTransferManager`） | 建议（否则退化为剪贴板） |
| `url_launcher` | 6.3.3 | 外链打开 | 建议（也可用 `Process.run('explorer', [url])`） |
| `window_manager` | **0.6.0**（0.7.x 要 Flutter ≥3.50） | 最小尺寸 / 无边框 / 关闭到托盘 | 可选（P5） |
| `tray_manager` | **0.8.3**（0.9.x 要 Flutter ≥3.50） | 托盘图标 | 可选（P5） |
| `launch_at_startup` | **0.5.1**（0.6.0 要 Flutter ≥3.50） | 开机自启 | 可选（P5） |
| `msix` | 3.18.0 | 打包 + 协议注册 + 包身份 | 建议（§11） |
| `win32_registry` | 3.0.3 | 未打包时写 `HKCU\Software\Classes\tieba` | 可选 |

> `window_manager` 0.6.0 是基于 `nativeapi` 的**破坏性重写**：新 API 导出 `Window` / `WindowManager` / `TitleBarStyle`，老 API（`windowManager` / `WindowListener` / `WindowOptions`）搬到 `package:window_manager/legacy.dart` 且已 `@Deprecated`；`waitUntilReadyToShow` / `ensureInitialized` / `getDevicePixelRatio` 在新 API 无对应。P5 用它之前先读 CHANGELOG。

---

## 4. 原生层：Kotlin → （少量）C++ + 纯 Dart

### 4.1 通道对照

| 通道 | 方法 | Android（Kotlin） | Windows |
|---|---|---|---|
| `frosted/cookies` | `read` | 4 个域 `CookieManager.getCookie` **反序**合并（`MainActivity.kt:230-251`） | Dart：`CookieManager.instance().getCookies(url:)` 逐 URL 反序合并（§4.3） |
| | `readRaw` | `getCookie(url)` | Dart：`getCookies(url:)` 拼 `k=v; …`，**宽域在前、host-only 在后** |
| | `inject` | `setCookie(... Domain=.baidu.com / .tieba.baidu.com)` | Dart：`setCookie` 两次（两个 domain），30 天过期 |
| | `clear` | `removeAllCookies` + `WebStorage.deleteAllData` | Dart：`deleteAllCookies()`（+ 可选 `WebStorage`，需实测） |
| `frosted/media` | `saveImage` / `saveVideo` | MediaStore 插入 | Dart：`dart:io` 写「图片 / 视频」已知文件夹，返回路径（§4.4） |
| `frosted/browser` | `open` | `ACTION_VIEW` | Dart：`url_launcher` 或 `Process.run('explorer', [url])` |
| | `initialLink` | `intent.dataString`（消费一次） | `app_links` 的 `getInitialLink()` |
| `frosted/share` | `shareText` / `shareImage` | `ACTION_SEND` + chooser / FileProvider | Dart：`share_plus`（`Share.share` / `shareXFiles`），失败退化为剪贴板 |
| `frosted/official` | `installed` / `open` | 查 `com.baidu.tieba` | **恒 false**（Windows 无官方客户端），并在 UI 上隐藏「用官方客户端」 |
| `frosted/scheduler` | `syncAutoSign` / `syncNoticeCheck` | AlarmManager + JobScheduler | **恒 false**；前台 `Timer` 逻辑原样可用；可选 schtasks（§7.1） |
| `frosted/deeplink` | stream | `onNewIntent` → sink / 排队 | `app_links` 的 `uriLinkStream`（运行期走 `WM_COPYDATA`） |
| `frosted/background` | `takeTask` / `finish` | 无头引擎 | 不实现 |

### 4.2 唯一必须改的 C++：`windows/runner/main.cpp`

```cpp
#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "app_links/app_links_plugin_c_api.h"   // ← 新增
#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // ← 新增：把链接转发给已在运行的实例并退出（这同时就是单实例方案）
  if (SendAppLinkToInstance()) {
    return EXIT_SUCCESS;
  }

  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  // ← 可选：液态玻璃 / shader 在 Impeller 下出问题时的兜底开关（§8.1）
  // project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);

  std::vector<std::string> command_line_arguments = GetCommandLineArguments();
  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);          // ← 桌面默认窗口
  if (!window.Create(L"TiebaFrosted", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }
  ::CoUninitialize();
  return EXIT_SUCCESS;
}
```

**命令行参数怎么到 Dart**（已核对引擎源码）：模板里 `GetCommandLineArguments()`（`utils.cpp:24-42`，`CommandLineToArgvW` 并跳过 argv[0]）→ `project.set_dart_entrypoint_arguments(...)` → 引擎 `dart_isolate.cc:937-939` 用 `InvokeMainEntrypoint(user_entrypoint_function, entrypoint_args)` 调 `main`。**所以 Windows 上深链参数落在 `main(List<String> args)`，不是 `Platform.executableArguments`**（后者语义是「可执行文件到脚本名之间的 flag」，`flutter run` 调试下为空）。`main.dart:38` 现在是 `Future<void> main() async`，要改成 `Future<void> main(List<String> args) async`。

**`app_links` 的两个硬约束**（来自其 Windows 文档与源码）：

1. 初始链接取自 `GetCommandLineW`，且**要求 `argc == 2`**（即「exe + 一条链接」）。**任何额外参数（比如 `--auto-sign`）都会让初始链接解析不到**——schtasks 方案（§7.1）必须绕开这一点（用 `Platform.environment` 或单独的入口判定，不要靠 `app_links`）。
2. 运行期新链接通过 `WM_COPYDATA`（`APPLINK_MSG_ID = WM_USER + 2`）投递给已有实例，所以 `SendAppLinkToInstance()` 是**必须**的（不做就会开出第二个窗口）。

### 4.3 Cookie 桥接（Windows 分支）

`native_channels.dart` 里加 `Platform.isWindows` 分支，**保持方法签名不变**（这样 `cookie_vault.dart` / `login_page.dart` / `repo.dart` 三个调用方零改动）：

```dart
// native_channels.dart（Windows 分支要点）
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

static const _cookieUrls = <String>[
  'https://tieba.baidu.com',
  'https://c.tieba.baidu.com',
  'https://wappass.baidu.com',
  'https://passport.baidu.com',
];

static Future<Map<String, String>> readCookies() async {
  if (!Platform.isWindows) { /* 现有 MethodChannel 逻辑 */ }
  final merged = <String, String>{};
  // 与 MainActivity.kt:237 的 keys.reversed() 同序：贴吧域名最后覆盖
  for (final url in _cookieUrls.reversed) {
    final list = await CookieManager.instance().getCookies(url: WebUri(url));
    for (final c in list) {
      if (c.name.isEmpty || c.value.isEmpty) continue;
      merged[c.name] = c.value;
    }
  }
  return merged;
}

static Future<String> readRawCookie({String url = 'https://tieba.baidu.com'}) async {
  if (!Platform.isWindows) { /* 现有逻辑 */ }
  final host = Uri.parse(url).host;
  final list = await CookieManager.instance().getCookies(url: WebUri(url));
  final wide = list.where((c) => c.domain != host);
  final hostOnly = list.where((c) => c.domain == host);
  // 关键：宽域在前、host-only 在后，host-only 覆盖同名（v1.1.4 那个 bug 的等价物）
  return [...wide, ...hostOnly]
      .where((c) => c.name.isNotEmpty && c.value.isNotEmpty)
      .map((c) => '${c.name}=${c.value}')
      .join('; ');
}

static Future<void> injectCookies(Map<String, String> cookies) async {
  if (!Platform.isWindows) { /* 现有逻辑 */ }
  final expires = DateTime.now()
      .add(const Duration(days: 30))
      .millisecondsSinceEpoch;
  for (final e in cookies.entries) {
    if (e.key.isEmpty || e.value.isEmpty) continue;
    for (final domain in const ['.baidu.com', '.tieba.baidu.com']) {
      await CookieManager.instance().setCookie(
        url: WebUri('https://tieba.baidu.com'),
        name: e.key,
        value: e.value,
        path: '/',
        domain: domain,
        expiresDate: expires,
        isSecure: true,
      );
    }
  }
}

static Future<void> clearCookies() async {
  if (!Platform.isWindows) { /* 现有逻辑 */ }
  await CookieManager.instance().deleteAllCookies();
}
```

> **不要用 `document.cookie` 兜底**：BDUSS / STOKEN 是 HttpOnly，JS 读不到。必须走 WebView2 原生 cookie manager（`getCookies` 拿得到 HttpOnly）。

### 4.4 媒体保存（纯 Dart）

```dart
Future<String> _knownFolder(String name) async {
  // 优先 win32 的 getKnownFolderPath(FOLDERID_Pictures / FOLDERID_Videos)；
  // 兜底 %USERPROFILE%\Pictures|%USERPROFILE%\Videos
  final home = Platform.environment['USERPROFILE'] ?? '';
  final dir = Directory(p.join(home, name, 'TiebaFrosted'));
  if (!await dir.exists()) await dir.create(recursive: true);
  return dir.path;
}
```

`saveImage` → 写 `Pictures\TiebaFrosted\tiebafrosted_<ts>.jpg`，返回完整路径；`saveVideo` → `Videos\TiebaFrosted\…`。UI 上把「已保存到相册」改成「已保存到 `<路径>`」并给一个「打开文件夹」（`Process.run('explorer', ['/select,', path])`）。

---

## 5. Dart 侧改动清单

| 文件 | 改什么 | 必要性 | 估时 |
|---|---|---|---|
| `pubspec.yaml` | 加 §3.6 的依赖（**注意版本钉死**）；`flutter: shaders:` 不用动（prism_ui 自己声明） | 必须 | 0.5 h |
| `lib/data/native_channels.dart` | 7 个通道加 `Platform.isWindows` 分支（cookie 走 inappwebview、media/browser/share 走纯 Dart、official/scheduler 恒 false、deeplink 走 app_links） | **必须** | 4 h |
| `lib/data/local_db.dart:302` | `open()` 桌面分支（`sqfliteFfiInit` + `databaseFactoryFfi` + 应用数据目录） | **必须** | 1 h |
| `lib/data/oksign_notifier.dart:95` | `supported` 加 Windows；`ensureReady` / `show` / `cancel` 按平台组装 settings 与 details；签到进度改 `WindowsProgressBar`；校验 guid / groupName | **必须** | 2.5 h |
| `lib/data/updater.dart:88-105` | 附件匹配按平台：Windows 认 `.msix` / `.exe` / `.zip`，`downloadUrl` 回落 `pageUrl`；文案不写「APK」；证书失败给可读文案 | **必须** | 1.5 h |
| `lib/data/media_saver.dart:37-73` | Windows 分支：写已知文件夹 + 返回路径；toast 文案改「已保存到 …」 | **必须** | 1.5 h |
| `lib/main.dart:38` | `main()` → `main(List<String> args)`；Windows 走 `app_links` 取初始链接；图片缓存上限桌面可放宽（160 MB → 256 MB） | **必须** | 1 h |
| `lib/app.dart:220-227` | `ViewScope(isMobile: !isDesktop)`；桌面换 `BaseScrollBehavior`（鼠标拖动 + ambient 滚动条） | **必须** | 1.5 h |
| `lib/ui/shell.dart:105-107, 227-232` | 深链改走 `app_links`（`uriLinkStream` + `getInitialLink`），保留 `openTiebaUrl` 分发逻辑 | **必须** | 1.5 h |
| **全仓 41 处 `HapticFeedback.*`** | 抽 `lib/ui/haptics.dart`：`Windows` 直接 return，其余平台 `try/catch`；机械替换 41 处调用 | **必须** | 1.5 h |
| **`packages/prism_ui/lib/app.dart:110`** | `SystemChrome.setSystemUIOverlayStyle` 加桌面早退 / `try/catch`（否则每次 build 抛 `MissingPluginException`） | **必须** | 0.5 h |
| `lib/ui/pages/login_page.dart` | `WebViewController` → Windows 用 `InAppWebView`；**抓 Cookie 的 8 次重试 + 催种 STOKEN 的逻辑原样保留** | **必须** | 2 h |
| `lib/ui/pages/web_page.dart` | 同上；`onNavigationRequest` → `shouldOverrideUrlLoading` | **必须** | 1.5 h |
| `lib/ui/nav.dart:6-27` | 桌面把 `dragBack` 默认置 false（鼠标左键拖动会误触返回），改用 Esc / Alt+← | 建议 | 1 h |
| `lib/ui/pages/settings_habit_page.dart:170-177` | 隐藏「预测性返回手势」 | 建议 | 0.5 h |
| `lib/ui/official_client.dart:50-97` | Windows 隐藏「用官方客户端」按钮（`hasOfficialTieba()` 恒 false） | 建议 | 0.5 h |
| `lib/ui/pages/about_page.dart` / `settings_more_page.dart` | 更新入口与「使用内置浏览器」文案按平台；Windows 可加「开机自启 / 最小化到托盘」 | 建议 | 1.5 h |
| `lib/ui/theme.dart:71-77` | `fontFamilyFallback` 首位是 `PingFang SC`（Windows 没有），确认 prism_ui 的 `appFontFamilyFallback`（`font.dart:8-14`）真的生效，否则补 `Microsoft YaHei UI` | 建议 | 0.5 h |
| `lib/app.dart:79-93` | 可选：Windows 用 `DynamicColorPlugin.getAccentColor()` 填「跟随系统强调色」 | 可选 | 1.5 h |
| `lib/background.dart` / `lib/main.dart:17-18` | 保留导出即可（Windows 不调用）；schtasks 方案另加 `--auto-sign` 入口（注意 `app_links` 的 `argc == 2` 约束） | 可选 | 2 h |

合计 **约 24–28 小时（3–3.5 人日）**，其余全部零改动。

---

## 6. 桌面形态适配

### 6.1 布局：双栏会自动生效，但 `isMobile` 必须改

`prism_ui/lib/adaptive.dart` 的判定：

```dart
bool get usesNavigationRail => MediaQuery.sizeOf(this).shortestSide >= 600;   // tabletMinShortestSide
bool get canShowTwoPane    => usesNavigationRail && MediaQuery.sizeOf(this).width >= 720;
```

默认窗口 1280×720（`main.cpp` 模板值）→ 短边 720 ≥ 600、宽 1280 ≥ 720 → **侧栏 + 双栏自动开启**，`shell.dart:405-433` 的 `TwoPaneScaffold` 与 `_DetailPlaceholder`（「从左边挑一个帖子」）直接可用。窗口缩到 < 720 宽时自动退回单栏 + 底栏，这正是平板适配已经验证过的路径（`test/tablet_layout_test.dart` 881 行覆盖了手机/平板不变量）。

**但 `app.dart:225` 硬编码 `isMobile: true`**，而 prism_ui 有 12 处以上按它分支（`navigator.dart:16-26`、`sheet.dart:98-289`、`scaffold.dart:444-612`、`context.dart:12`）。桌面必须传 `isMobile: false`，否则：弹窗走手机全屏 sheet、顶栏走紧凑模式、返回按钮位置不对。

建议同时补一条桌面不变量测试（照抄 `tablet_layout_test.dart` 的写法）：

```powershell
flutter test test\desktop_layout_test.dart --plain-name 桌面模式不变量
```

覆盖：窗口 1280×720 时侧栏在、`TwoPaneScaffold` 在、`isMobileView == false`；窗口 900×600（短边 600）时仍为桌面；窗口 700×500 时退回底栏且无侧栏。

### 6.2 输入：鼠标 / 键盘 / 滚动

| 项 | 现状 | 桌面要做什么 |
|---|---|---|
| 侧滑返回 | `CardPageRoute(dragBackEnabled: true)`（`nav.dart:24`） | 鼠标左键横拖会误触返回 → 桌面默认 `dragBack: false`；返回改 **Esc** / **Alt+←** / 左上角箭头 |
| 滚动 | `_FrostedScrollBehavior`（Clamping + 关 overscroll）；Flutter 默认 `dragDevices` **不含 mouse**（已核对 `scroll_configuration.dart` 的 `_kTouchLikeDeviceTypes`） | 桌面换 prism_ui 的 `BaseScrollBehavior`（`dragDevices` 含 mouse + `Scrollbar.ambient`）；滚轮本身不受 `dragDevices` 影响 |
| 滚动条 | 默认 `ScrollBehavior.buildScrollbar` 在 Windows 返回 `RawScrollbar` 且 **assert `details.controller != null`** | 用 prism_ui 的 `Scrollbar.ambient`（容忍 null controller），避免 debug 断言 |
| 长按 / 双击 | 底栏双击回顶、长按切号（`shell.dart:269-296`） | 鼠标右键更适合做「长按」语义；至少保证右键不误触 |
| 文本选择 | prism_ui 桌面用指针选择控件（`text_selection_controls.dart:17-33`） | 确认富文本（`rich_text.dart`）与楼中楼长按菜单在鼠标下可用 |
| 键盘 | prism_ui 有 `keyboard.dart`（ctrl/meta）与 `focus_*` 全套 | 加全局快捷键：Esc 返回、Ctrl+R 刷新当前页、Ctrl+F 搜索、Ctrl+1..4 切标签 |
| 触感 | 41 处 `HapticFeedback.*` | **不是「空转」而是抛 `MissingPluginException`**（引擎 `platform_handler.cc:454-518` 只实现剪贴板 / 系统音 / 退出 / initializationComplete）→ 必须加守卫（§5） |
| 拖拽上传 | 选图走 `ImagePicker` | 可选：加拖拽文件到窗口（`DropTarget`），P5 再做 |

### 6.3 窗口

- 最小尺寸建议 960×640（低于 720 宽会退回手机底栏形态，体验割裂）。
- `window_manager` **0.6.0** 可做：无边框标题栏（prism_ui 的 `ViewScope.windowControls` 已预留位）、关闭到托盘、记忆窗口位置。注意 0.6.0 是 nativeapi 重写版，老 API 在 `legacy.dart` 且已 deprecated。
- DPI：模板 `runner.exe.manifest` 已声明 `dpiAwareness=PerMonitorV2`，`win32_window.cpp` 按显示器 DPI 缩放并处理 `WM_DPICHANGED`；要实测 125% / 150% 缩放下 `quantizeImageCacheWidth`（`image_cache.dart:35-42`）的档位是否还够用。

### 6.4 字体

`theme.dart:71-77` 的 fallback 首位是 `PingFang SC`（macOS/iOS 字体），Windows 上要靠 prism_ui 的 `appFontFamilyFallback`（`font.dart:8-14`）映射到 `Microsoft YaHei UI`。落地时确认 `frostedTheme()` 没有绕过 prism_ui 的字体装配，否则 Windows 会掉到 `sans-serif` 默认字体。

---

## 7. 功能降级与替代

### 7.1 后台定时签到 / 后台通知检查（最大缺口）

| 能力 | Android | Windows 方案 |
|---|---|---|
| 应用运行时定时 | `AutoSignScheduler` 前台 `Timer`（`auto_sign_scheduler.dart:138-158`） | **原样可用** |
| 切回前台补签 | `onResume()`（`:96-101`） | **原样可用**（`didChangeAppLifecycleState` 在 Windows 上会派发） |
| 应用关闭后定时 | AlarmManager + JobScheduler + 无头引擎（`BackgroundTasks.kt` 285 行） | **没有**。两个选择：① 不做（应用开着才签）；② **schtasks**（P5 可选） |
| 开机恢复 | `FrostedBootReceiver` | schtasks 天然持久；不注册则无需处理 |
| 后台通知检查 | JobScheduler 周期任务 | 同上，退化为前台 `Timer`（`notice_center.dart:472`） |

**schtasks 方案的四个坑**（语法：`schtasks /Create /TN <name> /TR "\"<exe>\" <args>" /SC DAILY /ST 09:00 [/IT] [/RL LIMITED|HIGHEST] [/F]`）：

1. `/IT` = 仅当该用户**当前已登录**时才交互运行；不带 `/IT` 则任务非交互、只有本地资源可用。
2. Flutter Windows 应用**没有无窗口后台模式**——任务启动的是一个新进程，**必须配合单实例转发逻辑**（`SendAppLinkToInstance()`）否则会开出第二个窗口。
3. `/RL HIGHEST` 或以 SYSTEM 运行需要管理员权限。
4. **MSIX 打包应用的启动目标要用包身份（`shell:AppsFolder\<AUMID>`）而不是文件路径**（这一点本轮未确认，需要实测）。
5. 与 `app_links` 冲突：初始链接要求 `argc == 2`，所以 `--auto-sign` 这类参数会让深链解析失效——自动签到入口必须自己解析 `main(List<String> args)`，不要依赖 `app_links`。

### 7.2 其余差异

| 功能 | 处理 |
|---|---|
| 深链 `tieba://` / `com.baidu.tieba://unidispatch` | `app_links` + MSIX `protocol_activation`（**仅打包后生效，debug 下不生效**）或 `win32_registry` 写 `HKCU\Software\Classes\<scheme>`（`URL Protocol`="" + `shell\open\command` = `"<exe>" "%1"`，调试期用这个） |
| 深链 `https://tieba.baidu.com/p/xxx` | **做不到**（要百度域名托管 `app_uri_handler_hosts`）。与 iOS 同一个结论：产品文案不要承诺「从网页点进 App」 |
| 壁纸取色（Monet） | Windows 插件只给 `getAccentColor`（系统强调色），没有 `getCorePalette`；保持回落默认贴吧蓝，可选把强调色接成「跟随系统」 |
| 应用内更新 | 改为下载 `.msix` / 免安装 zip 后 `Process.run` 拉起安装器；或直接跳 Release 页 |
| 保存相册 | 写「图片 / 视频」文件夹 + toast 显示路径 + 「打开文件夹」 |
| 分享 | `share_plus`（Windows 分享面板）；失败退化为「复制到剪贴板」 |
| 官方客户端转交 | 恒不可用，隐藏入口 |
| 预测性返回 | Android 专属，隐藏开关 |
| 剪贴板 | Windows 可直接读（`Clipboard.getData`），可考虑做「粘贴链接直接打开」的桌面增强（P5 可选） |

---

## 8. 风险与验证方法

### 8.1 渲染：Impeller（最高技术风险，但比预想低）

**已核对引擎源码**：Windows 桌面在当前引擎版本**默认启用 Impeller（Vulkan）**：

```cpp
// D:\tools\flutter\engine\src\flutter\shell\platform\windows\flutter_windows_engine.cc:198-215
bool enable_impeller = true;
if (project_->impeller_switch() == FlutterImpellerSwitch::Enabled) { … }
else if (project_->impeller_switch() == FlutterImpellerSwitch::Disabled) { … }
// 之后还会补 --impeller-use-sdfs=true
```

- Android 版在 `AndroidManifest.xml:95-100` 用 `EnableImpeller` 关掉了 Impeller（走 Skia）；**Windows 没有 manifest 开关**：调试用 `flutter run --no-enable-impeller`，发布只能在 `main.cpp` 里 `project.set_impeller_switch(flutter::ImpellerSwitch::Disabled)`（`dart_project.h:148-154,197`）。官方声明未来会移除回退能力，所以**不要把「关 Impeller」当长期方案**。
- **好消息**：`prism_ui` 的 3 个 shader 已经按双后端写（全部用 `FlutterFragCoord()`；`crystal_glass.frag:7-8` 明确注释「runs natively on both Impeller and Skia，SkRuntimeEffect 1024-byte uniform cap」）。需要注意的是 `ImageFilter.shader` **只有 Impeller 支持**（其它后端抛错），而 Skia 是运行时编译 shader（动画前建议预缓存）。
- 验证方法：`flutter build windows --profile` 后跑 DevTools，看三档「液态玻璃：关 / 标准 / 超高」的 raster 时间；重点看信息流快速滚动与看图器缩放。`liquid_glass.frag` 的 uniform 数组很大（`uCurves[12]` / `uProfile[16]` / `uPills[6]` 等），**如果被迫关 Impeller，要单独验它在 Skia 的 1024 字节 uniform 上限下还能不能编译**。
- 兜底：设置页已有三档开关；必要时 Windows 默认降到「标准」。

### 8.2 WebView2 与登录

- 运行时缺失：`getWebViewVersion()` 返回 null 时要给出「请安装 WebView2 Runtime」引导（Win11 自带；Win10 需 Evergreen）。
- Cookie 顺序：`readRaw` 必须「宽域在前、host-only 在后」，否则 v1.1.4 那个「能看帖、不能回帖收藏」的 bug 会在 Windows 原样复发。联调时如果登录后写接口报未登录，**第一件事是打日志核对 cookie 覆盖顺序，别去查签名**。
- 登录页验证码拖动：现有代码已对登录页/内置浏览器关掉侧滑返回（`routes.dart:406-415`），这条在 Windows 必须保留；WebView2 的合成方式对拖拽手势的响应要实测。
- **关窗崩溃**：`flutter_inappwebview_windows` 0.6.0 有「关闭最后一个 WebView 时引擎 teardown 崩溃」的已知问题（master 上有修复但未发版）。P1 就要验：登录页开着直接关窗口。
- `clearCookies` 之外的 WebStorage / 缓存清理：Windows 实现需实测，不能假定。

### 8.3 MSIX 包身份

- 未打包 exe：`flutter_local_notifications_windows` 的 `cancel` 无效、通知会堆叠；`app_links` 的协议激活**只在打包后可用**（官方文档明说「won't work when debugging」）。
- 结论：**调试期用注册表注册 scheme + 用 `WindowsProgressBar` 做进度更新；发布走 MSIX。**

### 8.4 视频解码

Media Foundation 只用系统预装解码器、不支持 HLS。必须先确认贴吧视频的真实格式（mp4 / HLS / HEVC），再决定是直接播、降级为「用系统播放器打开」，还是上 `media_kit`（§3.2）。

### 8.5 SQLite

见 §3.3 的三个坑：默认路径在工作目录、调用在独立 isolate（测试用 `databaseFactoryFfiNoIsolate`）、native assets 失败会静默回退系统库。

### 8.6 账号风控（看起来该修但绝对不能修）

`core/device.dart:36-41` 的设备指纹硬编码为 `Pixel 8 / Google / Android 34 / 1080×2400`，`updateScreen` 从未被调用。**Windows 端必须继续上报这套 Android 指纹**——不要改成真实 PC 分辨率或 Windows UA，否则同一账号指纹跳变，容易触发贴吧风控。

### 8.7 其它

- `updater.dart:220` 的 `HttpClient` 在 Windows 走 BoringSSL + CryptoAPI；新机器懒加载根证书可能 `CERTIFICATE_VERIFY_FAILED`（dart-lang/sdk#52266），企业 MITM 代理的根证书必须已进 Windows 证书库。需要明确报错文案。
- 内存：桌面可放宽 `main.dart:41-43` 的 160 MB 图片缓存；但 `image_cache.dart:47-67` 的超长图限宽保护要保留。
- `flutter test` 在 Windows 上可直接跑（38 个测试文件 / 10,122 行），CI 里要一起跑。

---

## 9. 分阶段计划

| 阶段 | 目标 | 主要任务 | 产出/验收 | 人日 |
|---|---|---|---|---|
| **P0 骨架** | 能跑起来 | `flutter create --platforms=windows .`；改 `main.cpp`（`SendAppLinkToInstance`、窗口标题/尺寸）；`pubspec` 加依赖（钉版本）；**打两个平台通道守卫补丁（HapticFeedback / SystemChrome）**；`flutter run -d windows` 进首页 | 窗口里看到首页与侧栏，主题/暗色正常，控制台**没有** `MissingPluginException` | 1–1.5 |
| **P1 原生与插件（关键路径）** | 登录打通 | 决策门：inappwebview vs 自写 C++ 插件；cookie 桥接（read/readRaw/inject/clear，含覆盖顺序）；SQLite FFI；`main(List<String> args)` + app_links；关窗崩溃验证 | 登录后 BDUSS 落库，杀进程重启仍在线；**回帖与收藏不报未登录**；开着登录页关窗不崩 | 3–4.5 |
| **P2 桌面形态** | 像个桌面应用 | `ViewScope(isMobile: false)`；滚动行为与滚动条；关 dragBack + 全局快捷键；最小窗口尺寸；字体 fallback；桌面不变量测试 | 1280×720 双栏、900×600 单栏、700×500 底栏三种形态都不散 | 2–3 |
| **P3 主流程回归** | 功能对齐 | 首页/进吧/帖子/楼中楼/消息/我的/搜索/历史逐页对照 Android；四档配色、暗色、字号 0.85–1.3；隐藏 Android 专属设置项 | 与 Android 同页截图并排无结构差异 | 2–3 |
| **P4 媒体与输入** | 内容生产链路 | 视频（`video_player_win` + 格式降级 / media_kit 备选）；看图器；发帖选图；保存图片/视频到文件夹；分享面板；IME 输入 | 发一条带 3 图回复成功；视频可播或给出可读降级 | 2–3.5 |
| **P5 系统集成** | 平台细节 | 深链（注册表 + MSIX 两种）；通知（Windows 分支 + `WindowsProgressBar`）；更新页平台分支；可选 schtasks 定时签到；可选托盘/自启 | 冷启动带 `tieba://` 能直达帖子；签到通知可点进通知中心 | 2–3 |
| **P6 打包与分发** | 可发版 | MSIX 打包 + 签名；WebView2 运行时检测与引导；`flutter test` + `flutter analyze` 进 CI；GitHub Actions 出包 | 首个签名 MSIX 出现在 Release，装机可跑 | 2–3 |
| | | | **合计** | **14–21.5** |

关键路径：**P0 → P1**（WebView/Cookie 不通，后面全卡）。P2 与 P3 可并行。

---

## 10. 验收清单

**基础**

- [ ] 冷启动进首页 < 2 s（1280×720，i5 基线）
- [ ] 杀进程重启，登录态保留
- [ ] 深色 / 浅色 / 跟随系统三态切换无闪白
- [ ] 字号 0.85 / 1.0 / 1.3 三档下无截断、无溢出
- [ ] 125% / 150% DPI 缩放下布局不散
- [ ] **控制台没有 `MissingPluginException`（HapticFeedback / SystemChrome）**

**账号**

- [ ] 网页登录能抓到 BDUSS 并进入个人页
- [ ] 粘贴 Cookie 登录成功（含只贴 BDUSS 的半套凭据提示）
- [ ] 多账号切换、退出登录后 WebView cookie 被清
- [ ] **回帖 / 收藏 / 关注不报「未登录」**（v1.1.4 修过的 cookie 顺序问题，重点回归）
- [ ] 开着登录页直接关窗口不崩（inappwebview 0.6.0 的已知问题）

**浏览**

- [ ] 进吧 → 帖子 → 楼中楼 → 倒序 全链路
- [ ] 图片查看器缩放 / 保存（保存后文件真的在「图片\TiebaFrosted」）
- [ ] 视频播放或给出可读降级
- [ ] 搜索（帖子 / 吧 / 用户）

**内容生产**

- [ ] 发主题帖、回帖、带图（9 张上限）
- [ ] 点赞 / 收藏 / 关注
- [ ] 分享到系统面板（失败退化为剪贴板）

**桌面形态**

- [ ] 1280×720：侧栏 + 双栏，右栏占位文案正确
- [ ] 窗口缩到 < 720 宽：退回底栏单栏，无侧栏
- [ ] Esc / Alt+← 返回可用；鼠标左键横拖不会误触返回
- [ ] 列表有滚动条；滚轮与鼠标拖动都能滚
- [ ] 设置里看不到「预测性返回手势」与「用官方客户端」
- [ ] 深链：冷启动 `tieba://`、热启动（已运行时再点链接）都能跳

**系统**

- [ ] 签到进度通知可原地刷新（MSIX 打包后）或用进度条更新
- [ ] 点击通知直达对应帖子 / 通知中心 / 私信会话
- [ ] 未装 WebView2 Runtime 时有引导而不是白屏
- [ ] 更新检查给出 Windows 可用的下载物

**性能**

- [ ] 信息流快速滚动无持续掉帧（profile 模式 raster < 8 ms）
- [ ] 连续滚动 30 分钟内存稳定
- [ ] 液态玻璃三档可切，关档后无明显视觉断裂

---

## 11. CI / 分发

### 11.1 构建

```powershell
cd D:\coding\TiebaFrosted
$env:Path = "D:\tools\flutter\bin;" + $env:Path
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build windows --release        # 产物：build\windows\x64\runner\Release\
```

`video_player_win` 报 `MSB3073` 时用管理员 PowerShell 重跑；WebView 插件需要 `nuget.exe` 在 PATH。

### 11.2 两条分发路径

| 路径 | 适用 | 说明 |
|---|---|---|
| **MSIX（推荐）** | 正式发布 | `msix` 3.18.0 打包（`flutter pub run msix:create`）；`msix_config` 里配 `protocol_activation: tieba, com.baidu.tieba`（`app_links` 文档推荐做法，卸载时自动清理注册）；包身份让通知 `cancel` 与协议激活可用 |
| **免安装 zip** | 内测 / 快速试用 | 直接发 `Release\` 目录 zip；协议要自己写注册表（`win32_registry`）；通知 `cancel` 无效；SmartScreen 会提示未知发布者 |

**签名要求**（`msix` README）：`sign_msix` 默认 true；`certificate_path` + `certificate_password`；`publisher`（证书 Subject，Store 发布或无法自动识别时必填）；`signtool_options` 会覆盖前两者；`install_certificate` 默认 true（**默认用自签测试证书**）；走 Microsoft Store 时由 Store 自动重签名。

**SmartScreen 现状**：EV 证书自 2024 年起**不再**绕过 SmartScreen，与 OV 同等需要积累信誉；自签等同未签名；Store 的 MSIX 无警告；Win11 的 Smart App Control 会拦未签名文件；OV/EV 私钥自 2023-06 起需 HSM/硬件令牌；微软推荐 Azure Artifact Signing（约 $9.99/月）。

### 11.3 Workflow 草案

```yaml
name: windows-release
on:
  workflow_dispatch:
  push:
    tags: ['v*']

jobs:
  build:
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          channel: stable
      - run: flutter pub get
      - run: flutter analyze --no-fatal-infos
      - run: flutter test
      - run: flutter build windows --release
      - name: Package MSIX
        run: flutter pub run msix:create
        env:
          # 证书走 secrets；示例省略证书导入步骤
          MSIX_CERTIFICATE_PATH: ${{ secrets.MSIX_CERT_PATH }}
      - uses: actions/upload-artifact@v4
        with:
          name: tiebafrosted-windows
          path: build/windows/x64/runner/Release/
```

> 私有仓库的 Windows runner 分钟数按 2 倍计费；公开仓库额度通常够用。

### 11.4 运行时依赖

- **WebView2 Runtime**：Win11 自带；Win10 需 Evergreen（bootstrapper ~2 MB / Standalone Installer）。Fixed Version 随包 >250 MB，且 Win10 上要 `icacls` 授权。
- **VC++ 运行库**：application-local 方案要把 `msvcp140.dll`、`vcruntime140.dll`、`vcruntime140_1.dll` 放到 exe 同级并一起打 zip，否则用安装器确保用户有 C++ 运行库。
- **`WebView2Loader.dll`** 必须随包（静态链接或对应架构 DLL）。

---

## 12. 成本与周期

| 项 | 金额 | 备注 |
|---|---|---|
| 开发机 | ¥0 | 本机已具备 VS 生成工具 + Win10 SDK |
| 代码签名 | OV 约 ¥1,500–3,000/年（需 HSM/硬件令牌）；Azure Artifact Signing 约 $9.99/月 | 只有走 MSIX 才需要；zip 分发可先不签 |
| CI | 公开仓库通常 ¥0 | 私有仓库 Windows 分钟按 2 倍计费 |
| 人力 | 14–21.5 人日 | 熟悉本仓库的开发者 |

**排期建议**：2.5–3 周开发 + 1 周联调与内测反馈，合计 3.5–4 周出首个可装版本。

---

## 13. 待确认

1. **WebView 走哪条路？** `flutter_inappwebview`（快，但要确认 Android 侧共存、体积与「关窗崩溃」）还是自写 C++ WebView2 插件（Android 零影响，多 2–3 人日）——P1 第一天定。
2. **分发形态**：MSIX（要证书）还是免安装 zip（体验差一些但零成本）？
3. **后台定时签到**：只做「应用开着才签」，还是上 schtasks 隐藏窗口方案（+2 人日，且要解决单实例与 `argc == 2` 冲突）？
4. **贴吧视频格式**：是否 HLS / HEVC？决定是 `video_player_win` 直接播、降级，还是上 `media_kit`（多 ~30 MB DLL + LGPL/GPL 声明）。
5. **Windows 强调色**：是否把 `getAccentColor()` 做成「跟随系统强调色」选项（+1.5 h）？
6. **窗口形态**：标准标题栏，还是无边框 + 自绘标题栏（prism_ui 已预留 `windowControls`）？
7. **是否接受给 prism_ui 打补丁**：`SystemChrome` 那处必须改（内联的 `packages/prism_ui`），要不要顺手把补丁回馈到上游仓库？

---

## 附录 A：Android 与 Windows 行为差异总表

| 行为 | Android | Windows | 是否需要处理 |
|---|---|---|---|
| 网页→App 跳转 | intent-filter 抢 https | 只能自定义 scheme | 接受降级 |
| 应用内更新 | 下载 APK 安装 | 下载 MSIX / 跳发布页 | 必须改文案 |
| 壁纸取色 | Monet（`getCorePalette`） | 只有强调色（`getAccentColor`） | 已降级，可选增强 |
| 返回 | 系统返回键 + 侧滑 | Esc / Alt+← / 箭头 | 必须关 dragBack |
| 预测性返回 | Android 13+ 跟手预览 | 系统不派发 | 隐藏开关 |
| 滚动惯性 | Clamping | Clamping（可换 Bouncing） | 产品决策 |
| 滚动条 | 无 | 有（桌面必须有） | 换 scroll behavior |
| 触感 | `HapticFeedback` 可用 | **抛 `MissingPluginException`** | 必须加守卫 |
| 系统 UI 样式 | `SystemChrome` 可用 | **抛 `MissingPluginException`** | 必须打 prism_ui 补丁 |
| 通知 | 支持 | 支持（MSIX 才有 cancel） | 必须改初始化 |
| 保存相册 | MediaStore | 写「图片 / 视频」文件夹 | 必须改 |
| 剪贴板读取 | 可后台读 | 可直接读 | 可选增强 |
| 后台任务 | JobScheduler + 无头引擎 | 无（前台 Timer / schtasks） | 必须给降级 |
| 设备指纹 | Pixel 8 / Android 34 | **保持同一套** | 不要改 |
| 数据库位置 | 应用私有目录 | `RoamingAppData\<Company>\<Product>` | 必须改路径 |
| 图片缓存上限 | 160 MB | 可放宽到 256 MB | 建议改 |
| 视频解码 | ExoPlayer（全格式） | Media Foundation（系统解码器，无 HLS） | 必须测 |
| 渲染器 | Skia（已关 Impeller） | Impeller（默认，可关） | 必须测 |

## 附录 B：本文核对过的依据

**本机源码 / 引擎**

| 结论 | 依据 |
|---|---|
| Windows 默认启用 Impeller，可通过 `set_impeller_switch` 关闭 | `D:\tools\flutter\engine\src\flutter\shell\platform\windows\flutter_windows_engine.cc:198-215`、`client_wrapper\include\flutter\dart_project.h:148-154,197` |
| **Windows 不实现 `HapticFeedback` / `SystemChrome`**（只实现 `System.exitApplication`、剪贴板三个方法、`SystemSound.play`、`System.initializationComplete`，其余 `NotImplemented`） | `D:\tools\flutter\engine\src\flutter\shell\platform\windows\platform_handler.cc:454-518` |
| 命令行参数进 `main(List<String> args)` | `flutter_tools\templates\app\windows.tmpl\runner\main.cpp.tmpl:20-25`、`runner\utils.cpp:24-42`、`engine\src\flutter\runtime\dart_isolate.cc:937-939` |
| Flutter 默认 `dragDevices` 不含 mouse | `D:\tools\flutter\packages\flutter\lib\src\widgets\scroll_configuration.dart`（`_kTouchLikeDeviceTypes`） |
| 默认 `buildScrollbar` 在 Windows 返回 `RawScrollbar` 并 assert controller 非空 | 同上 `:160-172` |
| 模板默认窗口 1280×720、`dpiAwareness=PerMonitorV2` | `windows.tmpl\runner\main.cpp.tmpl:28-29`、`runner\runner.exe.manifest` |
| `impellerc.exe` 已随引擎分发 | `D:\tools\flutter\bin\cache\artifacts\engine\windows-x64\impellerc.exe` |
| 本机 Windows 工具链齐备 | `flutter doctor -v`（VS 生成工具 2022 17.14.37、Win10 SDK 10.0.26100.0、`windows` 设备在线） |
| prism_ui 已有 Windows 字体 / 键盘 / 滚动 / 布局分支 | `packages/prism_ui/lib/{font.dart:8-14, keyboard.dart:6-9, scroll_behavior.dart:9-55, adaptive.dart:8-52, adaptive_shell.dart:92-94, drag_back.dart:79-91, view_scope.dart:3-18}` |
| prism_ui shader 已是双后端写法 | `packages/prism_ui/shaders/{crystal_glass,ink_sparkle,liquid_glass}.frag`（全部用 `FlutterFragCoord()`；`crystal_glass.frag:7-8` 注释） |
| `ViewScope(isMobile: true)` 硬编码 | `lib/app.dart:220-227` |
| 动态取色 Windows 只实现 `getAccentColor` | `packages/dynamic_color/windows/dynamic_color_plugin.cpp:105-137`、`lib/dynamic_color.dart:13-27` |
| Cookie 必须以反序覆盖（贴吧域名最后） | `android/.../MainActivity.kt:230-251`、`lib/data/native_channels.dart:49-62` |
| 通知门禁是 Android-only | `lib/data/oksign_notifier.dart:95-96` |
| 更新只认 `.apk` | `lib/data/updater.dart:88-105` |
| 数据库用 `getDatabasesPath()` | `lib/data/local_db.dart:302-305` |
| 设备指纹硬编码 | `lib/core/device.dart:36-41` |
| 登录页 / 内置浏览器已关侧滑返回 | `lib/ui/routes.dart:406-415` |

**外部来源**

| 结论 | 来源 |
|---|---|
| `webview_flutter` 4.14.1 无 Windows 平台 | [pub.dev/packages/webview_flutter](https://pub.dev/packages/webview_flutter) |
| `webview_windows` 0.4.0 无 cookie 读 API、无导航拦截、需 WebView2 Runtime + nuget、事实上停更 | [pub.dev/packages/webview_windows](https://pub.dev/packages/webview_windows)、[WebviewController API](https://pub.dev/documentation/webview_windows/latest/webview_windows/WebviewController-class.html) |
| `flutter_inappwebview_windows` 0.6.0 有完整 `WindowsCookieManager` 与导航拦截；发布版落后 master 两年，有关窗崩溃等未发版修复 | [cookie_manager.dart 源码](https://raw.githubusercontent.com/pichillilorenzo/flutter_inappwebview/master/flutter_inappwebview_windows/lib/src/cookie_manager.dart)、[pub.dev/packages/flutter_inappwebview_windows](https://pub.dev/packages/flutter_inappwebview_windows) |
| `video_player_win` 3.3.2：Media Foundation、无 HLS、依赖系统解码器、MSB3073 需管理员 | [pub.dev/packages/video_player_win](https://pub.dev/packages/video_player_win) |
| `media_kit` 支持 hls / hevc，bundle libmpv + ANGLE，LGPL/GPL | [pub.dev/packages/media_kit](https://pub.dev/packages/media_kit) |
| `sqlite3` 3.x 用 hooks 打包，预编译含 Windows x64/x86/arm64；`sqlite3_flutter_libs` 已 EOL | [pub.dev/packages/sqlite3](https://pub.dev/packages/sqlite3)、[pub.dev/packages/sqlite3_flutter_libs](https://pub.dev/packages/sqlite3_flutter_libs) |
| `sqflite_common_ffi` 默认库路径在工作目录、调用在独立 isolate | [sqflite_common_ffi README](https://raw.githubusercontent.com/tekartik/sqflite/master/sqflite_common_ffi/README.md) |
| `flutter_local_notifications_windows` 4.0.1：无周期通知；`cancel` / `getActiveNotifications` 需包身份；插件自注册 AUMID；`guid` / `groupName` 非法抛 `ArgumentError`；支持进度条 | [pub.dev/packages/flutter_local_notifications_windows](https://pub.dev/packages/flutter_local_notifications_windows)、[WindowsInitializationSettings API](https://pub.dev/documentation/flutter_local_notifications_windows/latest/flutter_local_notifications_windows/WindowsInitializationSettings-class.html) |
| `app_links` 7.2.2 Windows：需 `SendAppLinkToInstance()`、初始链接要求 `argc == 2`、运行期走 `WM_COPYDATA`；MSIX `protocol_activation` 或注册表 | [pub.dev/packages/app_links](https://pub.dev/packages/app_links)、[doc/README_windows.md](https://raw.githubusercontent.com/llfbandit/app_links/main/doc/README_windows.md) |
| `window_manager` 0.7.x / `tray_manager` 0.9.x / `launch_at_startup` 0.6.0 要求 Flutter ≥3.50；3.47.6 用 0.6.0 / 0.8.3 / 0.5.1 | pub.dev API 与各包 CHANGELOG |
| `image_picker_windows` 不支持相机 / maxWidth / maxHeight / imageQuality / maxDuration | [image_picker_windows README](https://raw.githubusercontent.com/flutter/packages/main/packages/image_picker/image_picker_windows/README.md) |
| `path_provider_windows` 的 support 路径取自 VERSIONINFO；`shared_preferences_windows` 存 JSON 文件 | [path_provider_windows 源码](https://raw.githubusercontent.com/flutter/packages/main/packages/path_provider/path_provider_windows/lib/src/path_provider_windows_real.dart) |
| MSIX 签名参数与 SmartScreen 现状；WebView2 Fixed Version >250 MB 与 icacls 授权 | [msix README](https://raw.githubusercontent.com/YehudaKremer/msix/main/README.md)、[MS 代码签名选项](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options)、[SmartScreen 信誉](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation)、[WebView2 分发](https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/distribution) |
| Impeller 自 Flutter 3.47 起在 Windows 成为默认；`ImageFilter.shader` 仅 Impeller 支持 | [What's new in Flutter 3.47](https://flutter.dev/blog/whats-new-in-flutter-3-47)、[Impeller 文档](https://docs.flutter.dev/perf/impeller)、[Fragment shaders](https://docs.flutter.dev/ui/design/graphics/fragment-shaders) |
| Windows 上 `dart:io` HttpClient 用 BoringSSL + CryptoAPI，新机器懒加载根证书会 `CERTIFICATE_VERIFY_FAILED` | [dart-lang/sdk#52266](https://github.com/dart-lang/sdk/issues/52266) |
| schtasks 语法与 `/IT`、`/RL` 语义 | [schtasks 文档](https://learn.microsoft.com/en-us/windows/win32/taskschd/schtasks) |
