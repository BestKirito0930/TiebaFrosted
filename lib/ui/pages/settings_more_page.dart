import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/platform.dart';
import '../../data/image_cache.dart';
import '../../data/local_db.dart';
import '../../data/native_channels.dart';
import '../../data/settings.dart';
import '../../data/store.dart';
import '../nav.dart';
import '../widgets/common.dart';
import 'backup_restore_page.dart';

/// 数据、缓存与网络：备份恢复、缓存与历史清理、HTTPS 与内置浏览器。
class SettingsMorePage extends StatefulWidget {
  const SettingsMorePage({super.key});

  @override
  State<SettingsMorePage> createState() => _SettingsMorePageState();
}

class _SettingsMorePageState extends State<SettingsMorePage> {
  int? _diskCacheBytes;
  bool _clearingCache = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshCacheSize());
  }

  Future<void> _refreshCacheSize() async {
    final bytes = await TiebaImageCache.instance.diskUsageBytes();
    if (!mounted) return;
    setState(() => _diskCacheBytes = bytes);
  }

  Future<void> _clearImageCache() async {
    if (_clearingCache) return;
    setState(() => _clearingCache = true);
    try {
      await TiebaImageCache.instance.clear(includeFlutterImageCache: true);
      if (!mounted) return;
      setState(() {
        _diskCacheBytes = 0;
        _clearingCache = false;
      });
      showFrostedToast(context, '已清理图片缓存');
    } on Object {
      if (mounted) {
        setState(() => _clearingCache = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final cacheSubtitle = _clearingCache
        ? '正在清理内存与磁盘图片缓存…'
        : _diskCacheBytes == null
        ? '释放内存与磁盘图片缓存（计算中…）'
        : '已缓存 ${formatBytes(_diskCacheBytes!)}，点击释放内存与磁盘占用';

    return FrostedPage(
      title: '数据、缓存与网络',
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          const FrostedSectionTitle('数据与备份'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.backup, size: 20),
                title: const Text('备份与恢复（脱敏 JSON）'),
                subtitle: const Text('导出或恢复设置、屏蔽规则、置顶吧与备注，不含账号凭据'),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () => pushPage(context, const BackupRestorePage()),
              ),
            ],
          ),
          const FrostedSectionTitle('缓存与历史'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.storage, size: 20),
                title: const Text('清理图片缓存'),
                subtitle: Text(cacheSubtitle),
                onPressed: _clearingCache ? null : _clearImageCache,
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.delete, size: 20),
                title: const Text('清空全部浏览历史'),
                onPressed: () async {
                  final ok = await showFrostedConfirm(
                    context,
                    title: '清空浏览历史',
                    message: '确定清空所有帖子与贴吧的本地浏览历史？',
                    destructive: true,
                  );
                  if (ok == true && context.mounted) {
                    await context.read<LocalDb>().clearHistory();
                    if (context.mounted) {
                      final store = Provider.of<FrostedStore?>(
                        context,
                        listen: false,
                      );
                      await store?.reloadVisitedForums();
                      store?.clearReadThreadIds();
                    }
                    if (context.mounted) showFrostedToast(context, '已清空浏览历史');
                  }
                },
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.delete, size: 20),
                title: const Text('清空搜索历史'),
                onPressed: () async {
                  await context.read<LocalDb>().clearSearchHistory();
                  if (context.mounted) showFrostedToast(context, '已清空搜索历史');
                },
              ),
            ],
          ),
          const FrostedSectionTitle('网络'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.network, size: 20),
                title: const Text('优先使用 HTTPS'),
                subtitle: const Text('对贴吧接口和图片链接优先启用加密连接'),
                trailing: Switch(
                  value: settings.useHttps,
                  onChanged: settings.setUseHttps,
                ),
                onPressed: () => settings.setUseHttps(!settings.useHttps),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.openExternal, size: 20),
                title: const Text('使用内置浏览器'),
                subtitle: Text(
                  settings.useWebView
                      ? '站外链接在应用内打开，可随时切到系统浏览器'
                      : '站外链接交给系统浏览器打开',
                ),
                trailing: Switch(
                  value: settings.useWebView,
                  onChanged: settings.setUseWebView,
                ),
                onPressed: () => settings.setUseWebView(!settings.useWebView),
              ),
              if (frostedIsAndroid)
                FrostedListRow(
                  leading: const GlyphIcon(ActionGlyphs.phone, size: 20),
                  title: const Text('设为默认打开贴吧链接'),
                  subtitle: const Text('直达系统「默认打开」设置，接管贴吧网页与深链'),
                  trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                  onPressed: () async {
                    final ok = await NativeChannels.openDefaultLinksSettings();
                    if (!ok && context.mounted) {
                      showFrostedToast(
                        context,
                        '无法打开默认链接设置，请前往系统应用详情调整',
                        level: BannerLevel.error,
                      );
                    }
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
