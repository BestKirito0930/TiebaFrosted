import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../data/update_downloader.dart';
import '../../data/updater.dart';
import 'common.dart';

/// 应用内更新下载管理面板：展示下载状态、进度与错误，并驱动取消、重试、安装/打开。
///
/// - 可直接嵌入设置更新二级页，也可由 showUpdateDownloadDialog 包进 Prism AlertDialog；
/// - 默认监听 [UpdateDownloader.instance]，因此关闭弹窗/切换页面后后台下载继续；
/// - 下载完成且面板处于打开状态时自动尝试安装/打开一次；失败或需要授权时给出可见反馈。
class UpdateDownloadPanel extends StatefulWidget {
  const UpdateDownloadPanel({
    super.key,
    required this.info,
    this.downloader,
    this.autoStart = true,
    this.autoInstall = true,
    this.onOpenRelease,
    this.onBackground,
    this.onClosed,
  });

  final UpdateInfo info;

  /// 不传时使用 [UpdateDownloader.instance]。
  final UpdateDownloader? downloader;

  /// 面板挂载后是否自动开始/恢复下载。
  final bool autoStart;

  /// 下载完成时是否自动调起安装/打开一次（设置页常驻面板可关掉，交给用户点按钮）。
  final bool autoInstall;

  /// 点击「浏览器下载」时的动作；为空时不显示该按钮。
  final VoidCallback? onOpenRelease;

  /// 点击「后台下载」时的动作；为空时不显示该按钮。
  final VoidCallback? onBackground;

  /// 点击「稍后」关闭面板/弹窗的动作；为空时不显示该按钮。
  final VoidCallback? onClosed;

  @override
  State<UpdateDownloadPanel> createState() => _UpdateDownloadPanelState();
}

class _UpdateDownloadPanelState extends State<UpdateDownloadPanel>
    with WidgetsBindingObserver {
  bool _autoInstallAttempted = false;
  bool _installBusy = false;

  UpdateDownloader get _downloader =>
      widget.downloader ?? UpdateDownloader.instance;

  bool _isSameTarget(UpdateDownloader downloader) {
    final info = downloader.info;
    if (info == null) return false;
    return info.downloadUrl == widget.info.downloadUrl &&
        info.version == widget.info.version;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _downloader.addListener(_onDownloaderChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final d = _downloader;
      final sameTarget = _isSameTarget(d);
      if (sameTarget && d.state == UpdateDownloadState.ready) {
        // 打开弹窗时安装包已经就绪：不自动安装，交给用户点「立即安装」。
        _autoInstallAttempted = true;
        return;
      }
      if (!widget.autoStart) return;
      if (!d.isBusy || !sameTarget) {
        unawaited(d.start(widget.info));
      }
    });
  }

  @override
  void didUpdateWidget(covariant UpdateDownloadPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldDownloader = oldWidget.downloader ?? UpdateDownloader.instance;
    final newDownloader = _downloader;
    if (!identical(oldDownloader, newDownloader)) {
      oldDownloader.removeListener(_onDownloaderChanged);
      newDownloader.addListener(_onDownloaderChanged);
      _autoInstallAttempted = false;
      _installBusy = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _downloader.removeListener(_onDownloaderChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_downloader.recheckInstallPermission());
    }
  }

  void _onDownloaderChanged() {
    if (!mounted) return;
    final d = _downloader;
    if (widget.autoInstall &&
        !_autoInstallAttempted &&
        _isSameTarget(d) &&
        d.state == UpdateDownloadState.ready) {
      _autoInstallAttempted = true;
      unawaited(_install());
    }
    setState(() {});
  }

  Future<void> _install() async {
    if (_installBusy) return;
    setState(() => _installBusy = true);
    await _downloader.install();
    if (!mounted) return;
    setState(() => _installBusy = false);
  }

  Future<void> _retry() async {
    if (_installBusy) return;
    await _downloader.start(widget.info);
  }

  Future<void> _cancel() async {
    await _downloader.cancel();
  }

  Future<void> _openPermissionSettings() async {
    final opened = await UpdateInstaller.openInstallPermissionSettings();
    if (!opened && mounted) {
      showFrostedToast(
        context,
        '无法打开安装权限设置，请到系统设置中手动允许安装未知应用',
        level: BannerLevel.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final d = _downloader;
    final sameTarget = _isSameTarget(d);
    final state = sameTarget ? d.state : UpdateDownloadState.idle;
    final progress = sameTarget ? d.progress : null;
    final pct = progress != null ? '${(progress * 100).round()}%' : null;
    final speed = sameTarget ? formatTransferSpeed(d.bytesPerSecond) : '';
    final transferred = sameTarget
        ? (d.total > 0
              ? '${formatTransferBytes(d.received)} / ${formatTransferBytes(d.total)}'
              : formatTransferBytes(d.received))
        : widget.info.sizeLabel;

    final title = switch (state) {
      UpdateDownloadState.verifying => '正在校验安装包…',
      UpdateDownloadState.ready => '安装包已就绪',
      UpdateDownloadState.needPermission => '需要安装权限',
      UpdateDownloadState.failed => '更新下载失败',
      UpdateDownloadState.cancelled => '已取消下载',
      UpdateDownloadState.idle => '准备下载 v${widget.info.version}',
      UpdateDownloadState.downloading => '正在下载 v${widget.info.version}',
    };

    final actions = switch (state) {
      UpdateDownloadState.idle ||
      UpdateDownloadState.downloading ||
      UpdateDownloadState.verifying => <Widget>[
        TextButton(
          onPressed: () => unawaited(_cancel()),
          child: const Text('取消'),
        ),
        if (widget.onBackground != null)
          TextButton(onPressed: widget.onBackground, child: const Text('后台下载')),
      ],
      UpdateDownloadState.ready => <Widget>[
        if (widget.onClosed != null)
          TextButton(onPressed: widget.onClosed, child: const Text('稍后')),
        TextButton(
          onPressed: _installBusy ? null : () => unawaited(_install()),
          child: const Text('立即安装'),
        ),
      ],
      UpdateDownloadState.needPermission => <Widget>[
        if (widget.onClosed != null)
          TextButton(onPressed: widget.onClosed, child: const Text('稍后')),
        TextButton(
          onPressed: () => unawaited(_openPermissionSettings()),
          child: const Text('前往授权'),
        ),
      ],
      UpdateDownloadState.failed || UpdateDownloadState.cancelled => <Widget>[
        if (widget.onOpenRelease != null)
          TextButton(
            onPressed: widget.onOpenRelease,
            child: const Text('浏览器下载'),
          ),
        TextButton(
          onPressed: () => unawaited(_retry()),
          child: const Text('重试'),
        ),
      ],
    };

    final Widget body;
    if (state == UpdateDownloadState.downloading ||
        state == UpdateDownloadState.idle ||
        state == UpdateDownloadState.verifying) {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(
            value: state == UpdateDownloadState.verifying ? null : progress,
            minHeight: 6,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  state == UpdateDownloadState.verifying
                      ? '正在核对 SHA-256 完整性…'
                      : [
                          if (transferred.isNotEmpty) transferred,
                          if (speed.isNotEmpty) speed,
                        ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              if (pct != null && state != UpdateDownloadState.verifying)
                Text(
                  pct,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                ),
            ],
          ),
        ],
      );
    } else if (state == UpdateDownloadState.ready) {
      final size = formatTransferBytes(d.total > 0 ? d.total : d.received);
      final hint = switch (UpdateInstaller.activePlatform) {
        TargetPlatform.android => '点击「立即安装」调起系统安装器。',
        TargetPlatform.windows ||
        TargetPlatform.macOS ||
        TargetPlatform.linux => '点击「立即安装」用系统默认程序打开安装包。',
        _ => '点击「立即安装」打开已下载的安装包。',
      };
      body = Text(
        'TiebaFrosted v${widget.info.version} 已下载完成（$size）。$hint',
        style: AppTextStyle.footnote
            .of(context)
            .copyWith(color: scheme.onSurface, height: 1.45),
      );
    } else if (state == UpdateDownloadState.needPermission) {
      body = Text(
        'Android 需要允许 TiebaFrosted「安装未知应用」后才能启动安装器。授权后返回此页面即可点击「立即安装」。',
        style: AppTextStyle.footnote
            .of(context)
            .copyWith(color: scheme.onSurface, height: 1.45),
      );
    } else if (state == UpdateDownloadState.failed) {
      body = Text(
        d.error ?? '下载失败，可点击重试继续下载，或改用浏览器打开发布页。',
        style: AppTextStyle.footnote
            .of(context)
            .copyWith(color: scheme.onSurface, height: 1.45),
      );
    } else {
      body = Text(
        d.error ?? '下载已取消，可点击重试重新下载，或改用浏览器打开发布页。',
        style: AppTextStyle.footnote
            .of(context)
            .copyWith(color: scheme.onSurface, height: 1.45),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTextStyle.title3
              .of(context)
              .copyWith(color: scheme.onSurface, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        body,
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 4,
            children: actions,
          ),
        ),
      ],
    );
  }
}
