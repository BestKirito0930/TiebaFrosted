# TiebaFrosted v1.4.1

这一版新增 **Windows 桌面版**（同一套 Flutter 工程的第二个平台目标），并顺带把消息页的分页点赞与通知中心接上。

## 安装

### Android

| 文件 | 适用 |
| --- | --- |
| `TiebaFrosted-1.4.1-all.apk` | 通用包（arm64-v8a + armeabi-v7a + x86_64），推荐 |
| `TiebaFrosted-1.4.1-arm64.apk` | 仅 arm64-v8a，体积更小 |

```powershell
adb install -r TiebaFrosted-1.4.1-all.apk
```

- 最低 Android 7.0（API 24），targetSdk 36
- 包名 `com.tiebafrosted.app`，可覆盖升级或与 TiebaLite 共存
- 本包使用 debug 签名，仅供测试；正式分发请自行签名

### Windows 桌面版（新）

| 文件 | 适用 |
| --- | --- |
| `TiebaFrosted-1.4.1-win-x64.zip` | 免安装包，解压后双击 `tieba_frosted.exe` |
| `TiebaFrosted-1.4.1-win-x64.msix` | MSIX 安装包（自签证书，见下） |

- 需要 Windows 10 1809+ / Windows 11，以及 **WebView2 运行时**（Win11 自带；Win10 需装 Evergreen Runtime，否则登录页白屏）
- MSIX 用自签测试证书签名：装之前要么把证书放进「受信任人」，要么开开发模式后
  `Add-AppxPackage -Register AppxManifest.xml`；证书就在本 Release 的 `TiebaFrosted-1.4.1-dev-cert.cer`
  （`Import-Certificate -FilePath .\TiebaFrosted-1.4.1-dev-cert.cer -CertStoreLocation Cert:\CurrentUser\TrustedPeople`，
  或右键「安装证书」→ 本地计算机 → 受信任人，后者需要管理员）
- 版本号 `1.4.1`（build 24），MSIX 版本 `1.4.1.0`

## 重点更新

### 1. Windows 桌面版

- **一个工程两种形态**：窗口宽 ≥ 600dp 走平板布局（侧栏，≥ 720dp 再开双栏），拉窄到 600dp 以下自动变成手机布局（底栏单栏 + 手机版弹窗），拉回去又变回大屏；最小窗口 380×560
- **网页登录打通**：登录页跑在 WebView2 上，能从 cookie manager 里读 **HttpOnly** 的 `BDUSS` / `STOKEN`（`document.cookie` 做不到），抓取重试与「催种 STOKEN」的逻辑和手机端一致；`readRawCookie` 保持「宽域在前、host-only 在后」的顺序
- **鼠标右键 = 长按**：帖子卡片菜单、底栏长按切号、看长图操作、侧栏与设置行，全应用统一接管；右键点一下即出菜单，右键拖动不误触
- **桌面快捷键**：`Esc` / `Alt+←` 返回、`Ctrl+R` 刷新当前标签、`Ctrl+1…4` 切主标签；输入框聚焦时不抢键
- **系统通知**：签到通知用 Windows 原生 `WindowsProgressBar`，进度**原地刷新**而不是刷出一堆同名通知；AUMID 已注册，点击可回跳
- **深链与单实例**：`tieba://` / `com.baidu.tieba://` 免安装版写注册表、MSIX 版由清单声明；已开着的窗口用 `WM_COPYDATA` 转发，点链接不会开出第二个窗口
- **视频**：接 Media Foundation（`video_player_win`），播不了的格式（HLS / HEVC 缺解码器）可直接「用系统播放器打开」
- **桌面细节**：图片 / 视频保存到 `图片|视频\TiebaFrosted` 并提示真实路径；分享退化为复制到剪贴板；外链交给系统默认浏览器；更新检查认 `.msix` / `.zip`；WebView2 用户数据放在 `%LOCALAPPDATA%\TiebaFrosted`（不污染安装目录）

> **已知限制**：关闭程序时事件查看器会留一条 `coremessaging.dll` 的 APPCRASH 记录
> （`flutter_inappwebview_windows` 0.6.0 的 teardown 问题），进程退出码仍是 0、无弹窗、SQLite 数据完好。
> 排查过程与两条修复路线见 `docs/TiebaFrosted-Windows适配实施记录.md` §3.9。

### 2. 消息页分页点赞与通知接入

- 消息页支持分页加载与逐条点赞，通知中心接入新的通知拉取与已读逻辑

## 其他

- 桌面版另含：`flutter build apk` 不受影响（`flutter_inappwebview` 的 Android 实现用本地空壳顶掉，避免与 AGP 9.1 冲突）
- 测试：`flutter test` 338 个用例（新增桌面布局 10、右键长按 6、快捷键 6、更新包匹配 3）
- 完整改动记录：`docs/TiebaFrosted-Windows适配实施记录.md`
