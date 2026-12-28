import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../data/native_channels.dart';
import '../../data/update_downloader.dart';
import '../../data/updater.dart';
import 'common.dart';
import 'update_download_panel.dart';

/// 发现有新版本时的提示弹窗。返回 true 表示用户要立即去更新。
///
/// 调用方拿到 true 后应走 [startAppUpdate]（应用内下载/安装，或按平台回退发布页）。
Future<bool?> showUpdateDialog(
  BuildContext context,
  UpdateInfo info, {
  String currentVersion = '',
}) {
  final scheme = context.colorScheme;
  final notes = plainReleaseNotes(info.notes);
  return showFloatingDialog<bool>(
    context: context,
    child: AlertDialog(
      title: '发现新版本 v${info.version}',
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('稍后'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('去更新'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (currentVersion.isNotEmpty)
            Text(
              '当前版本 v$currentVersion',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: SingleChildScrollView(
                child: Text(
                  notes,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: scheme.onSurface),
                ),
              ),
            ),
          ],
          if (info.sizeLabel.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '安装包 ${info.sizeLabel}',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    ),
  );
}

/// 打开发布页：交给系统浏览器；没有可用浏览器时给出可见提示。
///
/// 不直接依赖路由层，设置页等调用方可通过 [showUpdateDownloadDialog] /
/// [startAppUpdate] 的 onOpenRelease 覆盖为自定义内置浏览器打开。
Future<void> openReleasePage(BuildContext context, [UpdateInfo? info]) async {
  final target = info?.targetReleaseUrl ?? FrostedUpdater.releasesPage;
  final opened = await NativeChannels.openInBrowser(target);
  if (!opened && context.mounted) {
    showFrostedToast(
      context,
      '没有找到可用的系统浏览器，请手动打开发布页：$target',
      level: BannerLevel.error,
    );
  }
}

/// 开始应用更新：
/// - Android / 桌面且具备安装包直链时走内建下载器与下载管理弹窗；
/// - iOS 不支持应用内安装、或没有当前平台附件直链时回退打开发布页。
Future<void> startAppUpdate(
  BuildContext context,
  UpdateInfo info, {
  UpdateDownloader? downloader,
  VoidCallback? onOpenRelease,
}) async {
  final canDownloadInApp =
      info.hasDirectDownload &&
      !kIsWeb &&
      defaultTargetPlatform != TargetPlatform.iOS;
  if (!canDownloadInApp) {
    if (onOpenRelease != null) {
      onOpenRelease();
      return;
    }
    if (context.mounted) await openReleasePage(context, info);
    return;
  }
  await showUpdateDownloadDialog(
    context,
    info,
    downloader: downloader,
    onOpenRelease: onOpenRelease,
  );
}

/// 打开内建更新下载/安装进度弹窗。关闭弹窗不会中断后台下载。
///
/// 传 [onOpenRelease] 可覆盖「浏览器下载」的默认动作（单测或自定义入口用）。
Future<void> showUpdateDownloadDialog(
  BuildContext context,
  UpdateInfo info, {
  UpdateDownloader? downloader,
  VoidCallback? onOpenRelease,
  bool autoStart = true,
  bool autoInstall = true,
}) {
  final navigator = Navigator.of(context);
  return showFloatingDialog<void>(
    context: context,
    child: AlertDialog(
      title: '应用更新',
      showRim: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 240, maxWidth: 300),
        child: UpdateDownloadPanel(
          info: info,
          downloader: downloader ?? UpdateDownloader.instance,
          autoStart: autoStart,
          autoInstall: autoInstall,
          onOpenRelease: () {
            if (navigator.canPop()) navigator.pop();
            final callback = onOpenRelease;
            if (callback != null) {
              callback();
              return;
            }
            if (context.mounted) unawaited(openReleasePage(context, info));
          },
          onBackground: () {
            if (context.mounted) {
              showFrostedToast(context, '正在后台下载更新，可在设置「检查更新」查看进度');
            }
            if (navigator.canPop()) navigator.pop();
          },
          onClosed: () {
            if (navigator.canPop()) navigator.pop();
          },
        ),
      ),
    ),
  );
}
