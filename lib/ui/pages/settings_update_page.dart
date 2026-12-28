import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../../data/update_downloader.dart';
import '../../data/updater.dart';
import '../routes.dart';
import '../widgets/common.dart';
import '../widgets/update_dialog.dart';
import '../widgets/update_download_panel.dart';

/// 应用更新：检查版本、自动检查开关、内建下载器进度管理与发布页。
class SettingsUpdatePage extends StatefulWidget {
  const SettingsUpdatePage({super.key});

  @override
  State<SettingsUpdatePage> createState() => _SettingsUpdatePageState();
}

class _SettingsUpdatePageState extends State<SettingsUpdatePage> {
  @override
  void initState() {
    super.initState();
    final updater = context.read<FrostedUpdater>();
    if (updater.currentVersion.isEmpty) {
      unawaited(updater.loadCurrentVersion());
    }
  }

  Future<void> _check() async {
    final updater = context.read<FrostedUpdater>();
    await updater.check(force: true);
    if (!mounted) return;
    final info = updater.latest;
    if (info == null) {
      if (updater.error != null) {
        showFrostedToast(context, updater.error!, level: BannerLevel.error);
      } else {
        final version = updater.currentVersion;
        showFrostedToast(
          context,
          version.isEmpty ? '已经是最新版本' : '已经是最新版本 v$version',
        );
      }
      return;
    }
    final go = await showUpdateDialog(
      context,
      info,
      currentVersion: updater.currentVersion,
    );
    if (go == true && mounted) {
      await startAppUpdate(
        context,
        info,
        onOpenRelease: () => openExternalUrl(context, info.targetReleaseUrl),
      );
    }
  }

  Future<void> _downloadOrOpen(UpdateInfo info) async {
    final canDirect =
        info.hasDirectDownload &&
        !kIsWeb &&
        defaultTargetPlatform != TargetPlatform.iOS;
    if (!canDirect) {
      await openExternalUrl(context, info.targetReleaseUrl);
      return;
    }
    await UpdateDownloader.instance.start(info);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final updater = context.watch<FrostedUpdater>();
    return ListenableBuilder(
      listenable: UpdateDownloader.instance,
      builder: (context, _) {
        final scheme = context.colorScheme;
        final downloader = UpdateDownloader.instance;
        final info = updater.latest;
        final version = updater.currentVersion;
        final downloadMatches =
            info != null && downloader.info?.version == info.version;
        final canDirect =
            info != null &&
            info.hasDirectDownload &&
            !kIsWeb &&
            defaultTargetPlatform != TargetPlatform.iOS;
        return FrostedPage(
          title: '应用更新',
          body: ListView(
            padding: EdgeInsets.only(
              top: pageTopInset(context) + 4,
              bottom: MediaQuery.paddingOf(context).bottom + 24,
            ),
            children: [
              const FrostedSectionTitle('当前版本'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: FrostedCard(
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: ShapeDecoration(
                          color: scheme.primaryContainer,
                          shape: styleShape(context, AppCorner.lg),
                        ),
                        child: GlyphIcon(
                          SettingsGlyphs.update,
                          size: 24,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              version.isEmpty
                                  ? 'TiebaFrosted'
                                  : 'TiebaFrosted v$version',
                              style: AppTextStyle.headline.of(context),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              updater.checking
                                  ? '正在检查更新…'
                                  : updater.hasUpdate
                                  ? '发现新版本 v${updater.latest!.version}'
                                  : '从 GitHub Releases 检查更新与安装包',
                              style: AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (info != null) ...[
                const FrostedSectionTitle('发现新版本'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: FrostedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'v${info.version}',
                                style: AppTextStyle.title3.of(context),
                              ),
                            ),
                            if (info.sizeLabel.isNotEmpty)
                              FrostedTag(label: info.sizeLabel),
                          ],
                        ),
                        if (plainReleaseNotes(info.notes, maxLines: 8)
                            case final notes when notes.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            notes,
                            style: AppTextStyle.footnote
                                .of(context)
                                .copyWith(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.45,
                                ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        if (downloadMatches &&
                            downloader.state != UpdateDownloadState.idle)
                          UpdateDownloadPanel(
                            info: info,
                            downloader: downloader,
                            autoStart: false,
                            autoInstall: false,
                            onOpenRelease: () =>
                                openExternalUrl(context, info.targetReleaseUrl),
                          )
                        else if (downloader.isBusy && !downloadMatches)
                          Text(
                            '另一个版本的安装包正在下载，请先取消当前任务后再下载 v${info.version}。',
                            style: AppTextStyle.footnote
                                .of(context)
                                .copyWith(color: scheme.error),
                          )
                        else ...[
                          FilledButton.icon(
                            onPressed: () => unawaited(_downloadOrOpen(info)),
                            icon: GlyphIcon(
                              canDirect
                                  ? ActionGlyphs.download
                                  : ActionGlyphs.openExternal,
                              size: 18,
                            ),
                            label: Text(
                              canDirect ? '下载更新 v${info.version}' : '打开发布页下载',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              const FrostedSectionTitle('更新管理'),
              FrostedSettingsGroup(
                children: [
                  FrostedListRow(
                    leading: const GlyphIcon(ActionGlyphs.refresh, size: 20),
                    title: const Text('自动检查更新'),
                    subtitle: const Text(
                      '冷启动时节流检查 GitHub Releases，并仅在发现新版本时提醒',
                    ),
                    trailing: Switch(
                      value: settings.autoCheckUpdates,
                      onChanged: settings.setAutoCheckUpdates,
                    ),
                    onPressed: () => settings.setAutoCheckUpdates(
                      !settings.autoCheckUpdates,
                    ),
                  ),
                  FrostedListRow(
                    leading: const GlyphIcon(SettingsGlyphs.update, size: 20),
                    title: const Text('检查更新'),
                    subtitle: Text(
                      updater.checking
                          ? '正在检查…'
                          : updater.hasUpdate
                          ? '发现新版本 v${updater.latest!.version}'
                          : '手动检查 GitHub Releases 是否有新版本',
                    ),
                    trailing: updater.hasUpdate
                        ? FrostedTag(label: '新', color: scheme.error)
                        : const GlyphIcon(Glyphs.chevronForward, size: 16),
                    onPressed: updater.checking ? null : _check,
                  ),
                  FrostedListRow(
                    leading: const GlyphIcon(
                      ActionGlyphs.openExternal,
                      size: 20,
                    ),
                    title: const Text('GitHub 发布页'),
                    subtitle: const Text('在浏览器查看全部版本、更新说明与附件'),
                    trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                    onPressed: () =>
                        openExternalUrl(context, FrostedUpdater.releasesPage),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
