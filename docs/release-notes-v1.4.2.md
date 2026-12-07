# TiebaFrosted v1.4.2

这一版把**回复**重做成半屏面板，**评论区样式**（卡片 / 融合 / 行距留白）变成一等设置，并补上**平板模式开关**；
同时修掉了内置浏览器打开第三方 App 链接（百度网盘等）必失败的问题。

Windows 桌面版与 Android 版都在本 Release 里，**同一个包同时支持 Windows 与 Android**。

## 安装

### Android

| 文件 | 适用 |
| --- | --- |
| `TiebaFrosted-1.4.2-all.apk` | 通用包（arm64-v8a + armeabi-v7a + x86_64），拿不准选这个 |
| `TiebaFrosted-1.4.2-arm64.apk` | 仅 arm64-v8a，体积更小，近几年手机/平板都适用 |

```powershell
adb install -r TiebaFrosted-1.4.2-all.apk
```

- 最低 Android 7.0（API 24），targetSdk 36
- 包名 `com.tiebafrosted.app`，可覆盖升级，可与官方贴吧 / TiebaLite 共存
- 本包使用 debug 签名，仅供测试；正式分发请自行签名

### Windows 桌面版

| 文件 | 适用 |
| --- | --- |
| `TiebaFrosted-1.4.2-win-x64.zip` | 免安装包，解压后双击 `tieba_frosted.exe` |
| `TiebaFrosted-1.4.2-win-x64.msix` | MSIX 安装包（自签证书） |

- 需要 Windows 10 1809+ / Windows 11，以及 **WebView2 运行时**（Win11 自带；Win10 未装 Evergreen Runtime 时登录页会白屏）
- MSIX 用自签测试证书签名，证书在本 Release 的 `TiebaFrosted-1.4.2-dev-cert.cer`：

  ```powershell
  Import-Certificate -FilePath .\TiebaFrosted-1.4.2-dev-cert.cer -CertStoreLocation Cert:\CurrentUser\TrustedPeople
  Add-AppxPackage .\TiebaFrosted-1.4.2-win-x64.msix
  ```

  或者开开发模式后 `Add-AppxPackage -Register AppxManifest.xml`
- **沿用 1.4.1 的同一张证书**（同 `CN=TiebaFrosted Dev`、同指纹），已装 1.4.1 MSIX 的设备可直接覆盖升级，不用先卸载

### iOS

CI 会额外产出一个**未签名 IPA**（`TiebaFrosted-1.4.2-25-unsigned.ipa`，用 AltStore / Sideloadly / TrollStore 自签）。

> **⚠️ 手上没有 iOS 实机，这一版 iOS 完全没验过。**
> 只有 `flutter build ios --release --no-codesign` 这一道编译通过，启动、登录、发帖、私信、通知、
> 深链、视频这些**一条都没在真机或模拟器上跑过**。iOS 包请当作实验品，
> 遇到问题欢迎带着日志开 issue，但不要指望它能当日常客户端。

## 重点更新

### 1. 半屏回复面板

原来回复走整页 `ReplyPage`，发一条短评要把上下文全盖住。现在换成半屏面板（`ReplySheet` + `FrostedHalfSheet`）：

- **帖子回复 / 楼层评论 / 楼中楼回复**三种入口统一走同一个面板，面板顶部显示被回复的楼层与摘录，不会回错楼
- **拖拽物理**：进门走欠阻尼弹簧（440ms 收稳、约 1% 过冲），可上拖展开、下滑收起，速度会被弹簧承接；中断也连续，不跳帧
- **楼中楼回评自动补前缀**：回复指定楼中楼时按贴吧协议补「回复 昵称 :」，重复触发不会叠加两层
- **表情面板**非线性展开；**最多 9 图**上传，带逐张进度
- **草稿持久化**：按「帖子 + 楼层 + 楼中楼」分键存进 SQLite，误关面板、切后台、杀进程后回来还在
- **桌面端 `Ctrl+Enter` 直接发送**；移动端悬浮键盘避让

### 2. 评论区样式（卡片 / 融合）与行距留白

- **设置升到一级**：设置 → 界面与外观 → **评论区样式**，进去有实时预览（用真实楼层渲染，切什么看到什么）
- **行距与留白可调**：滑杆 70%–160%，等比缩放楼间距（卡片 8dp / 融合 14dp 基准）与楼内留白；100% 就是原先那套，可一键重置
- **融合样式补齐卡片的能力**：补上**回复按钮**（与「赞」并排）、补上**等级徽标**、ID/时间/IP 属地改成与卡片同一份文案与字号、时间统一走「刚刚 / N 分钟前 / 今天 HH:mm / MM-DD」
- **操作按钮列对齐**：给计数留固定字位，不管有没有赞数、赞数是 1 位还是 2 位，「回复」和「赞」在每一楼都停在同一列
- **留白收紧**：楼层间距 10→8（卡片）/ 18→14（融合），卡片内边距 14→12，昵称与元信息不再被「…」按钮撑开一大截

### 3. 平板模式开关

设置 → 界面与外观 → **平板模式**，三态：跟随屏幕（默认）/ 总是平板 / 总是手机。

- 拨开关就钉住当前形态：窄屏也能用「侧栏 + 双栏」的平板骨架，平板也能退回「底栏 + 单栏」
- 双栏仍要宽度 ≥ 720dp，412dp 宽的手机钉成平板只会得到侧栏 + 单栏（两栏在手机宽度上没法读）
- 钉住的只是骨架：触屏设备的弹窗/顶栏仍是手机口径，不会变成桌面那套

### 4. 内置浏览器打开第三方 App 链接

贴吧里大量链接指向网盘（`bdnetdisk://`）、`intent://`、`mailto:` 等非 http 协议，以前点了一律变成 `net::ERR_UNKNOWN_URL_SCHEME` 白页：

- 非 http(s) 协议拦截后**交给系统拉起对应 App**；`intent://` 解析成真实 Intent，失败时回落到 `browser_fallback_url`
- 部分国内 App 没声明 `BROWSABLE`，会自动降级再试一次；仍未装 App 且能还原成网页的（如网盘分享），直接打开网页
- 屏蔽 `file:` / `content:` / `chrome:` 等本地敏感协议，不让网页把用户导去读本地文件
- 隐藏 iframe 里的自定义协议拉起（网盘常用）同样拦截，不会让整页变成错误页
- 贴吧 `checkurl` 中转页补了无协议 / `//` 开头等畸形 `url` 参数的归一

## 其他

- Windows 桌面版为 1.4.1 引入、本版继续维护：双栏 + 侧栏、WebView2 抓 HttpOnly Cookie 登录、右键=长按、系统通知、`tieba://` 深链、`Esc` / `Alt+←` / `Ctrl+R` / `Ctrl+1…4`
- **Windows 已知限制**：关闭程序时事件查看器会留一条 `coremessaging.dll` 的 APPCRASH 记录（`flutter_inappwebview_windows` 0.6.0 的 teardown 问题）。进程退出码仍是 0、无弹窗、SQLite 数据完好，排查与修复路线见 `docs/TiebaFrosted-Windows适配实施记录.md` §3.9
- 修复 CI：iOS 工作流以前会在 tag 上重写 Release 标题与说明（把所有平台的 Release 覆盖成「(iOS)」并冲掉更新说明），现在只在 Release 不存在时才创建，已有说明不会再被动

## 测试情况

- `flutter analyze`：No issues
- `flutter test`：**369 个用例全绿**（1.4.1 是 338，本版新增 31：回复面板、评论区样式与行距、平板模式、外链协议）
- Android：release 包在 Android 14 模拟器上安装、启动，抽查首页两栏/单栏与设置项落盘；回复面板、卡片/融合、行距滑杆、外链跳转在前面几轮的 debug 构建上逐项走查过（同一份代码）
- Windows：release 包在本机 Windows 11 上验证启动、窗口缩放与快捷键；MSIX 沿用 1.4.1 证书，覆盖升级路径已验证签名一致
- **iOS：无实机，未验证**（见上文）

---

完整改动记录见仓库 `docs/` 与各版本说明文件。
