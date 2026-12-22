# TiebaFrosted v2.0.0 — MD Glass 双设计语言

一套客户端，两种完整设计语言：**Prism 液态玻璃 × Material 3 Expressive**。升级后默认保留你熟悉的 Prism 液态玻璃与全部历史参数，账号、关注列表与本地数据都不动；随时可以在「设置 → 外观与 MD Glass」或全新的 4 屏引导页里一键切换，体验这套 **MD Glass 2.0** 的新外观。

- **MD Glass 双设计语言引擎**：新增 `Material 3 Expressive` 风格，与 `Prism 液态玻璃` 共存；两种风格各自记住配色方案与底栏形态，切回 Prism 无损恢复所有磨砂、折射与底栏参数。
- **HCT 动态色阶 & AMOLED 纯黑**：解除旧版表面覆写，支持 `Expressive`（表现力）/ `Fidelity`（品牌保真）等风格与 **标准 / 中等 / 高对比** 三档无障碍对比度；双风格均支持 **AMOLED 纯黑深色**，M3 容器明度按 `0 → 4 → 6 → 11 → 16` 分层。
- **M3 Expressive 组件与排版**：分段圆角列表卡片、统一 **76dp 贴底标准导航栏**（内置手势条安全区）、首页「一键签到」圆形 FAB / 吧内「发帖」与帖内「回复」Extended FAB 自动避让、折叠顶栏与 Scrolled-Under 变色、28dp 圆角弹窗与底部面板、加粗滑杆、`ConnectedButtonGroup` 与 `ExpressiveLoadingIndicator`。
- **预测性返回与国产 ROM 兼容优化**：M3 页面支持跟手返回预览（缩放 + 圆角 + 透出真实底页），并针对 ColorOS / HyperOS / OriginOS 等机型补上可自动退让的左边缘手势兜底。
- **全新 4 屏 2.0 欢迎引导页**：实时对比 Prism 与 M3 效果、快速设置深色 / 纯黑 / 主题色；跳过时严格保留默认 Prism 风格，永不反复弹出，设置内可随时重温。

## 安装

### Android

| 文件 | 适用 |
| --- | --- |
| `TiebaFrosted-2.0.0-all.apk` | 通用包（arm64-v8a + armeabi-v7a + x86_64），拿不准选这个 |
| `TiebaFrosted-2.0.0-arm64.apk` | 仅 arm64-v8a，体积更小，近几年手机/平板都够用 |

```powershell
adb install -r TiebaFrosted-2.0.0-all.apk
```

- 最低 Android 7.0（API 24），targetSdk 36
- 包名 `com.tiebafrosted.app`，可从 `v1.6.0+2038` 直接覆盖升级，可与官方贴吧 / TiebaLite 共存
- 构建号 **2040**（大于 1.6.0 的 2038）
- 发布包仍是 debug 签名，自己长期用没问题；要正式分发请自己换签名

### Windows 桌面版

| 文件 | 适用 |
| --- | --- |
| `TiebaFrosted-2.0.0-win-x64.zip` | 免安装包，解压后双击 `tieba_frosted.exe` |

- 需要 Windows 10 1809+ / Windows 11，以及 **WebView2 运行时**（Win11 自带）
- 本次未提供 MSIX（本机无签名证书），使用免安装 zip 即可

### iOS

CI 会在打 tag 时产出一个**未签名 IPA**（`TiebaFrosted-2.0.0-2040-unsigned.ipa`，用 AltStore / Sideloadly / TrollStore 自签）。

> **⚠️ 作者手上没有 iOS 实机，iOS 端依然没有真机验证，请当作实验包使用。**

## 这版都改了啥

### 1. MD Glass 双设计语言引擎

- `prism_ui` 升级为 MD Glass 2.0 双设计语言引擎：默认 `Prism 液态玻璃`，可在「设置 → 外观与 MD Glass」或 2.0 欢迎页中一键切到 `Material 3 Expressive`。
- 采用分层存储：深色 / 纯黑 / 对比度 / 主题色 / 调色盘 / 自定义背景 / 圆角 / 字号 / 平板模式等全局共享；只有配色方案（`color_style` vs `m3_color_style`）与底栏形态（`dock_layout` vs `m3_dock_layout`）按风格各自独立存档，来回切换互不串味。
- M3 下自动关闭 LiquidGlassScope 与磨砂相关绘制，不叠加组件级模糊，省电且与 Prism 的磨砂边界清晰；原液态玻璃参数原样保留。

### 2. 动态色阶、AMOLED 纯黑与对比度

- 解除旧版色彩引擎对表面色阶的覆写，M3 模式输出纯正 HCT 动态色盘；新增 `Expressive`（M3 默认）与 `Fidelity` 两种配色方案，Prism 保留原有四档配色。
- 新增 **标准 / 中等 / 高对比** 三档无障碍对比度，双风格可用；新增 **AMOLED 纯黑深色**，黑底并非简单压成纯黑，M3 下各容器仍保留 `0 → 4 → 6 → 11 → 16` 的明度层次。
- 状态层、PressSparkle 水波纹、M3 排版标尺与 Expressive 弹簧动效接入新风格。

### 3. M3 Expressive 组件与页面精修

- 分段圆角列表卡片：外 16dp / 内 4dp、2dp 缝隙，按压带弹性形变。
- 导航：默认 76dp 贴底标准导航栏（含手势条安全区）；首页圆形「一键签到」FAB，吧内「发帖」与帖内「回复」Extended FAB 随滚动折叠并自动避让底栏、键盘与安全区。
- 顶栏：设置 / 吧主页等使用 Medium / Large 折叠顶栏，信息流与详情页保持 64dp 紧凑顶栏并支持 Scrolled-Under tonal 变色。
- 细节：「我的」页面用户卡片与设置分组卡片宽度对齐，帖子顶部贴吧胶囊精确居中，底栏「正序 / 倒序 / 热门」分组不挤字。
- 控件：28dp 圆角弹窗与底部面板（Drag Handle）、加粗轨道的止点滑杆、`ConnectedButtonGroup`、`ExpressiveLoadingIndicator`、SearchBar、FAB、Badge 与统一下拉刷新。

### 4. 预测性返回与国产 ROM 兼容

- 修复部分系统首帧发送 `(0,0)` / `progress=0` 导致后续手势进度被丢弃的问题。
- M3 `SharedAxisPageRoute` 支持页内跟手返回预览：缩放 `1.0 → 0.90` + `28dp` 圆角 + 侧移，底层页面保持实色并叠加柔和压暗遮罩，不闪黑底。
- 针对 ColorOS / HyperOS / OriginOS 等部分国产 ROM 不派发系统返回进度的机型，增加可自动退让的左边缘 200dp 拇指区手势避让兜底；检测到原生进度或已回到根页面时自动撤销。

### 5. 2.0 欢迎引导页与一次性 Star 请求

- 全新 4 屏 MD Glass 2.0 欢迎引导：品牌欢迎 → Prism / Material 3 真渲染实时对比与直选 → 深色 / AMOLED 纯黑 / 主题色 / 配色快配 → 3 张效率指南卡片（底栏手势、排版与个性、平板双栏 / 一键全签 / Windows 快捷键）。
- 新装与 1.x 老用户升级到 2.0 后首次进入均展示一次；可随时「跳过」，跳过时严格保留默认 Prism 与全部老配置，之后不再自动弹出；设置与关于页可重新打开。
- 新增一次性「求 Star」页：第二次冷启动时展示一次，显示后即记录，之后不再弹出（不点也完全不影响使用）。

### 6. 依然保留的熟悉体验

- 平板 / 横屏自适应：M3 80dp 侧栏 / Prism 48dp 侧栏 + 可拖拽双栏 + 应用内三态「平板模式」开关。
- 一键全签、定时自动签到与进度通知；自定义背景图与 Monet 取色；5 分类独立字号调节；底栏排序与滚动隐藏。
- 本地私信、屏蔽白名单、语音 / 视频播放、草稿箱、长帖阅读进度等 1.6.0 的全部能力继续保留。

## 测试情况

- `flutter analyze --no-pub --no-fatal-infos`：No issues found
- `flutter test --no-pub`：**563 个用例全绿**（含 `version_code_test`、双风格平板布局回归、`v2_onboarding_test` 与 `v2_star_ask_test`）
- `packages/prism_ui/test/widgets/md_glass_test.dart`：9 个用例全绿（色阶 / 对比度 / 纯黑 / M3 组件与预测性返回）
- Android 14 模拟器（雷电，2509FPN0BC）：`adb install -r` 覆盖安装 `TiebaFrosted-2.0.0-all.apk` 两次均返回 `Success`，安装后 `versionCode = 2040` / `versionName = 2.0.0`
- Windows：release 构建通过
- iOS：无实机，未验证（由 tag 触发的 CI 产出未签名 IPA）

## 升级说明

- 版本号：`2.0.0+2040`（`msix_version: 2.0.0.0`）
- 新装与老用户升级均默认使用 **Prism 液态玻璃**，已有账号、关注列表与液态玻璃设置完整保留。
- 欢迎在 [Issues](https://github.com/ashshay/TiebaFrosted/issues) 反馈真机体验，尤其是不同国产 ROM 上的边缘预测性返回表现。

---

完整改动记录见 `docs/` 与各版本说明文件。
