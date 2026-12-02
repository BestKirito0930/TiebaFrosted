# packages/ — 内联的 UI 依赖

这两个包原本是 **本机 FlClash 检出目录里的 path 依赖**（`D:/coding/repos/FlClash/plugins/...`），
换台机器 clone 下来根本找不到，`flutter pub get` 直接失败：

```
Because tieba_frosted depends on dynamic_color from path which doesn't exist
(could not find package dynamic_color at "D:/coding/repos/FlClash/plugins/dynamic_color"),
version solving failed.
```

为了让仓库自包含，这份**源码快照已经内联进仓库**，`pubspec.yaml` 用相对路径引用：

```yaml
dependencies:
  prism_ui:
    path: packages/prism_ui
  dynamic_color:
    path: packages/dynamic_color
```

| 包 | 版本 | 上游 | 许可 | 快照来源 |
| --- | --- | --- | --- | --- |
| `prism_ui` | 0.1.2 | <https://github.com/chen08209/prism_ui> | **GPL-3.0** | FlClash 检出的 `plugins/prism_ui`，commit `63450c0` + 本地未提交改动（含新增 `shaders/crystal_glass.frag`） |
| `dynamic_color` | 2.1.0 | <https://pub.dev/packages/dynamic_color> | **Apache-2.0** | FlClash 检出的 `plugins/dynamic_color`（去掉 Material 半部分的原生实现） |

内联时排除了 `.git`、`.dart_tool`、`build`、`pubspec.lock`，其余（`lib/`、`shaders/`、
`android/`、`linux/`、`macos/`、`windows/`、`LICENSE`、`NOTICE`、`README`）原样保留。

## 刷新快照

```powershell
robocopy D:\coding\repos\FlClash\plugins\prism_ui packages\prism_ui /E `
  /XD .git .dart_tool build /XF pubspec.lock
robocopy D:\coding\repos\FlClash\plugins\dynamic_color packages\dynamic_color /E `
  /XD .git .dart_tool build /XF pubspec.lock

flutter pub get
flutter analyze --no-fatal-infos
flutter build apk --debug
```

`prism_ui` 是 GPL-3.0，任何改动随本仓库一起按 GPL-3.0 发布（见根目录 `THIRD-PARTY-NOTICES.md`）。
