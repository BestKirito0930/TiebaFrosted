# TiebaFrosted v1.3.2

这一版聚焦 120Hz 高刷真机的移动端滑动流畅度，落地全链路渲染、合成层、订阅粒度、后台解码与超长图防护优化；同时改进帖子评论区切换排序后的滚动定位，并修复看图页长图放大时无法右滑切换其余楼层图片的问题。

## 安装

| 文件 | 适用 |
| --- | --- |
| `TiebaFrosted-1.3.2-all.apk` | 通用包（arm64-v8a + armeabi-v7a + x86_64），推荐 |
| `TiebaFrosted-1.3.2-arm64.apk` | 仅 arm64-v8a，体积更小 |

```powershell
adb install -r TiebaFrosted-1.3.2-all.apk
```

- 最低 Android 7.0（API 24），targetSdk 36
- 包名 `com.tiebafrosted.app`，可覆盖升级或与 TiebaLite 共存
- 本包使用 debug 签名，仅供测试；正式分发请自行签名
- 版本号 `1.3.2`（build 21）

## 移动端滑动性能优化

- **恢复 Vulkan Impeller**：通过 `manifestPlaceholders` 按构建类型分流，Release / Profile 启用 Impeller（Vulkan），仅 Debug 保留 Skia 以兼容旧模拟器驱动
- **毛玻璃降载与离屏摘除**：顶/底栏 `FrostedBlurBar` 模糊半径从 `sigma 22` 降至 `sigma 12` 并隔离 `RepaintBoundary`；新增 `FrostedSlideHidden`，顶栏与悬浮底栏完全滑出视口后自动切入 `Offstage`，彻底撤除隐藏期每帧合成开销；高频图片与视频封面由 `ClipRSuperellipse` 降级为硬件快路径 `ClipOval` / `ClipRRect`
- **消除空闲控制器与过度重建**：`PressScale` 改为懒建 `AnimationController` 与按下期短生命周期 `ScrollPosition` 监听；静态操作计数取消多余 `AnimatedSwitcher`；折叠头去掉逐帧 `FontWeight.lerp` 并对 `actions` 做结构比对；滚动显隐新增方向累积迟滞防抖（过 `240dp` 后连续下滑 `> 24dp` 隐藏，上滑 `< -16dp` 恢复），全链路 `watch` 收窄为细粒度 `select`，帖子详情页顶/底栏显隐改由局部 `ValueNotifier` 驱动不再重建楼层树
- **后台解析与零主线程阻塞**：`>= 32KB` 的 Protobuf 与 JSON 响应及大快照编解码迁入 `Isolate.run`；图片与快照缓存补齐代际号防 `clear()` 竞态与串行落盘队列；翻页吸收新 `tbs` 静默落库不再推 WebView 或广播全树重建；屏蔽正则与通知状态补齐内存缓存；全部列表触底分页延后至帧末触发
- **超长图防护与惰性列表缓冲**：列表图默认解码上限封顶 `1080px`、内联表情按显示像素动态限宽、高宽比 `> 3` 的超长图自动压窄解码尺寸防止冲空 `ImageCache`；纯文本表情/链接解析增加 `512` 条 LRU 缓存；话题详情、搜吧与用户主页近期动态改为惰性 `SliverList`，高频列表统一设置 `600px` 预渲染缓冲区

## 交互改进与修复

- **评论区切换排序定位优化**：帖子详情页切换「正序 / 倒序 / 热门」时直接定位到评论区顶部而非主楼顶部，并在重拉期间保留占位加载视图避免视口回弹
- **修复长图放大无法右滑翻页**：看图页改为按页隔离横向可平移余量判断（`canPanHorizontally`），长图自动铺满屏宽或放大图拖至左右边缘后，左右横滑可直接切换至其余楼层的图片，竖向仍专注 1.6× 长图阅读

## 验证

- `flutter analyze` → 无问题（0 error, 0 warning, 0 info）
- `flutter test` → **218/218 通过**（新增滑动性能回归、评论排序定位与长图放大横滑翻页用例）
- `flutter build apk --release` → 通用包 58.3 MB / arm64 包 21.5 MB（已核实 Release Manifest `EnableImpeller="true"`）
