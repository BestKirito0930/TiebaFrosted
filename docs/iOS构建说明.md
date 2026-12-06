# iOS 分支说明（构建与安装）

`ios` 分支 = `main` 的全部 Flutter/Dart 代码 + iOS 平台工程 + 一条 macOS Actions 流水线。
Android 目录与主分支保持一致，iOS 相关改动不影响 Android 产物。

## 目录

| 路径 | 说明 |
| --- | --- |
| `ios/` | Flutter iOS 平台工程（Runner、xcworkspace、xcassets、Swift 桥接） |
| `ios/Runner.xcodeproj` | `IPHONEOS_DEPLOYMENT_TARGET = 15.0`，插件走 Swift Package Manager（无 Podfile） |
| `ios/Runner/TiebaWebSession.swift` | `frosted/cookies` 通道：读 / 注入 / 清理贴吧 Cookie（WKWebView 共享 cookie store） |
| `.github/workflows/ios.yml` | macOS runner：`flutter build ios --release --no-codesign` → 打包未签名 IPA |

## 构建产物

流水线在每次推送到 `ios` 分支时运行，产物为 **未签名 IPA**：

```
TiebaFrosted-<版本>-unsigned.ipa
TiebaFrosted-<版本>-unsigned.ipa.sha256
```

下载位置：仓库 Actions → 对应 run → Artifacts → `TiebaFrosted-iOS-unsigned`。
推送 `v*` 标签时，IPA 会同时附加到对应的 GitHub Release。

## 本地 / 手动构建

需要 macOS + **Xcode 26 以上**（`video_player_avfoundation 2.12` 用了 iOS 26 SDK 的 Swift 6.2 接口，Xcode 16.4 编不过）+ Flutter 3.47.6：

```bash
flutter pub get
flutter build ios --release --no-codesign

mkdir -p Payload
cp -R build/ios/iphoneos/Runner.app Payload/Runner.app
zip -qry TiebaFrosted-unsigned.ipa Payload
```

## 安装

未签名包不能直接双击装进 iPhone，需要自己签名后再装：

- **Sideloadly / AltStore（Windows / macOS 均可）**：用 Apple ID 免费证书签名，7 天有效期，最多 3 个 App。
- **TrollStore**（支持的系统版本）：直接安装 IPA，无有效期限制。
- **开发者证书 + 描述文件**：`codesign -f -s "Apple Development: ..."` 后走 Xcode Devices 或 `ios-deploy`。

## 当前 iOS 侧实现范围

| 通道 | Android | iOS |
| --- | --- | --- |
| `frosted/cookies` | ✅ | ✅ `TiebaWebSession.swift` |
| `frosted/media`（存图 / 存视频） | ✅ | 未实现，Dart 侧抛 `MissingPluginException` 后由调用方降级 |
| `frosted/browser` / `frosted/share` / `frosted/official` / `frosted/scheduler` | ✅ | 未实现，Dart 侧静默降级 |

也就是说：iOS 版目前能登录（网页登录抓 Cookie、粘贴 BDUSS 登录）、浏览、发帖回帖；
保存到相册、系统分享、跳官方贴吧、原生定时签到这几项在 iOS 上是降级状态，后续按需补 Swift 实现。
