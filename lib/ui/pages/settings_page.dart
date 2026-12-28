import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/custom_images.dart';
import '../../data/font_scale.dart';
import '../../data/notice_center.dart';
import '../../data/settings.dart';
import '../../data/store.dart';
import '../../data/update_downloader.dart';
import '../../data/updater.dart';
import '../routes.dart';
import '../settings_index.dart';
import '../widgets/common.dart';
import '../widgets/donation_dialog.dart';
import '../widgets/profile_header.dart';
import '../widgets/remote_image.dart';

/// 设置总入口页：顶部账号卡 + 四组语义入口 + 关键词/拼音首字母搜索直达。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final TextEditingController _search = TextEditingController();
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _closeSearch() {
    _search.clear();
    setState(() {
      _searching = false;
      _query = '';
    });
  }

  List<Widget> _buildSearchResults(BuildContext context, ColorScheme scheme) {
    final hits = searchSettingsIndex(_query);
    if (_query.trim().isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
          child: Text(
            '支持中文、别名或拼音首字母搜索，如「行距 / hj」「平板 / pb」「无图 / wt」「备份 / bf」「更新 / gx」。',
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ];
    }
    if (hits.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 42),
          child: FrostedEmpty(
            title: '没有匹配的设置项',
            message: '换个关键词或拼音首字母试试',
            icon: ActionGlyphs.filter,
          ),
        ),
      ];
    }
    return [
      FrostedSectionTitle('匹配结果（${hits.length} 项）'),
      FrostedSettingsGroup(
        children: [
          for (final entry in hits)
            FrostedListRow(
              leading: FrostedTag(label: entry.section),
              title: Text(entry.title),
              subtitle: Text(
                entry.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => entry.onOpen(context),
            ),
        ],
      ),
    ];
  }

  Widget _buildBody(
    FrostedSettings settings,
    ColorScheme scheme,
    FrostedUpdater updater,
  ) {
    final themeSummary = switch (settings.darkMode) {
      1 => '浅色',
      2 => '深色',
      _ => '跟随系统',
    };
    final glassSummary = switch (settings.liquidGlass) {
      LiquidGlassLevel.off => '关闭',
      LiquidGlassLevel.standard => '标准',
      LiquidGlassLevel.ultra => '超高',
    };
    final isM3 = settings.isM3;
    final store = context.watch<FrostedStore>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsAccountCard(store: store),
        const SizedBox(height: 4),
        const FrostedSectionTitle('外观与布局'),
        FrostedSettingsGroup(
          children: [
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.appearance, size: 20),
              title: const Text('主题与外观'),
              subtitle: Text(
                '${isM3 ? 'M3 Expressive' : 'Prism 液态玻璃'} · $themeSummary · '
                '${isM3 ? (settings.pureBlack ? '纯黑' : '标准色阶') : '玻璃$glassSummary'} · '
                '圆角 ${(settings.cornerScale * 100).round()}%',
              ),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => openSettingsTheme(context),
            ),
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.wallpaper, size: 20),
              title: const Text('背景与头图'),
              subtitle: Text(_backgroundSummary(settings)),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => openBackgroundSettings(context),
            ),
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.typography, size: 20),
              title: const Text('字体与排版'),
              subtitle: Text(
                '标题 ${_percent(settings, FontCategory.title)} · '
                '正文 ${_percent(settings, FontCategory.body)} · '
                '回复 ${_percent(settings, FontCategory.reply)} · '
                '楼中楼 ${_percent(settings, FontCategory.subpost)}',
              ),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => openSettingsFont(context),
            ),
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.layout, size: 20),
              title: const Text('布局与导航'),
              subtitle: Text(_layoutSummary(context, settings)),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => openSettingsLayout(context),
            ),
          ],
        ),
        const FrostedSectionTitle('内容与体验'),
        FrostedSettingsGroup(
          children: [
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.reading, size: 20),
              title: const Text('浏览与显示'),
              subtitle: Text(_browseSummary(settings)),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => openSettingsCustom(context),
            ),
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.commentStyle, size: 20),
              title: const Text('评论区样式'),
              subtitle: Text(_commentSummary(settings)),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => openSettingsComment(context),
            ),
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.interaction, size: 20),
              title: const Text('互动与习惯'),
              subtitle: Text(_interactionSummary(settings)),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => openSettingsHabit(context),
            ),
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.shield, size: 20),
              title: const Text('屏蔽与净化'),
              subtitle: Text(
                '已配置 ${store.blocks.length} 条规则 · 视频贴 / 低等级 / 投票推广过滤',
              ),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => openSettingsBlock(context),
            ),
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.checkIn, size: 20),
              title: const Text('自动签到'),
              subtitle: Text(
                settings.autoSign
                    ? '每日 ${settings.autoSignHour.toString().padLeft(2, '0')}:${settings.autoSignMinute.toString().padLeft(2, '0')} 自动签到 · mSign 批量全签'
                    : '支持 mSign 批量全签与每日定时签到',
              ),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => openSettingsOkSign(context),
            ),
          ],
        ),
        const FrostedSectionTitle('通知与数据'),
        FrostedSettingsGroup(
          children: [
            Builder(
              builder: (context) {
                final center = context.watch<NoticeCenter>();
                final unread = center.unreadCount;
                return FrostedListRow(
                  leading: const GlyphIcon(
                    SettingsGlyphs.notification,
                    size: 20,
                  ),
                  title: const Text('通知与提醒'),
                  subtitle: Text(_noticeSummary(center, settings)),
                  trailing: unread > 0
                      ? FrostedTag(label: '$unread', color: scheme.error)
                      : const GlyphIcon(Glyphs.chevronForward, size: 16),
                  onPressed: () => openSettingsNotice(context),
                );
              },
            ),
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.storage, size: 20),
              title: const Text('数据、缓存与网络'),
              subtitle: const Text('备份与恢复 · 缓存与历史清理 · HTTPS 与内置浏览器'),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => openSettingsMore(context),
            ),
          ],
        ),
        const FrostedSectionTitle('系统与关于'),
        FrostedSettingsGroup(
          children: [
            _SettingsUpdateEntry(updater: updater, scheme: scheme),
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.about, size: 20),
              title: const Text('关于 TiebaFrosted'),
              subtitle: const Text('版本与开源协议 · 项目主页 · 重温 2.0 欢迎页'),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => openAbout(context),
            ),
            FrostedListRow(
              leading: const GlyphIcon(SettingsGlyphs.support, size: 20),
              title: const Text('捐赠与支持'),
              subtitle: const Text('赞赏码 · 自愿赠予，感谢支持'),
              trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
              onPressed: () => showDonationDialog(context),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final updater = context.watch<FrostedUpdater>();
    final scheme = Theme.of(context).colorScheme;
    final bodyChildren = _searching
        ? _buildSearchResults(context, scheme)
        : <Widget>[_buildBody(settings, scheme, updater)];

    final searchActions = _searching
        ? [TextButton(onPressed: _closeSearch, child: const Text('取消'))]
        : [
            IconButton(
              key: const ValueKey('settings-search-button'),
              onPressed: () => setState(() => _searching = true),
              tooltip: '搜索设置',
              icon: const GlyphIcon(Glyphs.search, size: 20),
            ),
          ];

    if (settings.isM3) {
      return PrismScaffold(
        bar: const ZeroAppBar(),
        body: CustomScrollView(
          slivers: [
            M3CollapsingAppBarSliver(
              title: '设置',
              leading: const FrostedBackButton(),
              size: M3AppBarSize.medium,
              actions: searchActions,
            ),
            if (_searching)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                  child: SearchField(
                    controller: _search,
                    autofocus: true,
                    hintText: '搜索设置项 / 拼音首字母',
                    onChanged: (v) => setState(() => _query = v),
                    onSubmitted: () => setState(() => _query = _search.text),
                  ),
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.only(
                top: 4,
                bottom: MediaQuery.paddingOf(context).bottom + 24,
              ),
              sliver: SliverList.list(children: bodyChildren),
            ),
          ],
        ),
      );
    }

    return FrostedPage(
      title: '设置',
      titleWidget: _searching
          ? SearchField(
              controller: _search,
              autofocus: true,
              hintText: '搜索设置项 / 拼音首字母',
              onChanged: (v) => setState(() => _query = v),
              onSubmitted: () => setState(() => _query = _search.text),
            )
          : null,
      actions: searchActions,
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: bodyChildren,
      ),
    );
  }
}

class _SettingsUpdateEntry extends StatelessWidget {
  const _SettingsUpdateEntry({required this.updater, required this.scheme});

  final FrostedUpdater updater;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: UpdateDownloader.instance,
      builder: (context, _) {
        final downloader = UpdateDownloader.instance;
        final downloadVersion = downloader.info?.version;
        final active = downloadVersion == updater.latest?.version;
        final summary = !active
            ? _updateSummary(updater)
            : switch (downloader.state) {
                UpdateDownloadState.downloading =>
                  '正在下载 v$downloadVersion${downloader.progress == null ? '' : ' · ${(downloader.progress! * 100).round()}%'}',
                UpdateDownloadState.verifying => '正在校验 v$downloadVersion 安装包…',
                UpdateDownloadState.ready => 'v$downloadVersion 安装包已就绪 · 点击安装',
                UpdateDownloadState.needPermission =>
                  'v$downloadVersion 等待安装授权',
                UpdateDownloadState.failed => 'v$downloadVersion 下载失败 · 点击查看重试',
                UpdateDownloadState.cancelled => 'v$downloadVersion 已取消下载',
                UpdateDownloadState.idle => _updateSummary(updater),
              };
        return FrostedListRow(
          leading: const GlyphIcon(SettingsGlyphs.update, size: 20),
          title: const Text('应用更新'),
          subtitle: Text(summary),
          trailing: updater.hasUpdate
              ? FrostedTag(label: '新', color: scheme.error)
              : const GlyphIcon(Glyphs.chevronForward, size: 16),
          onPressed: () => openSettingsUpdate(context),
        );
      },
    );
  }
}

class _SettingsAccountCard extends StatelessWidget {
  const _SettingsAccountCard({required this.store});

  final FrostedStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final account = store.currentAccount;
    final count = store.accounts.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: FrostedCard(
        padding: EdgeInsets.zero,
        onPressed: () => openSettingsAccount(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              if (account != null)
                Avatar(url: account.portrait, size: 48)
              else
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: scheme.primaryContainer,
                    shape: styleShape(context, AppCorner.lg),
                  ),
                  child: GlyphIcon(
                    SettingsGlyphs.account,
                    size: 25,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account == null ? '添加贴吧账号' : account.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.headline.of(context),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      account == null
                          ? '登录同步通知与收藏 · 游客也可直接浏览'
                          : '已保存 $count 个账号 · ${store.canWrite ? '凭据状态正常' : '需补全 ${store.writeBlockReason}'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GlyphIcon(
                Glyphs.chevronForward,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _percent(FrostedSettings settings, FontCategory category) =>
    '${(settings.tuningOf(category).scale * 100).round()}%';

String _commentSummary(FrostedSettings settings) {
  final style = settings.commentStyle == CommentStyle.merged ? '融合' : '卡片';
  final percent = (settings.commentSpacing * 100).round();
  return '$style · 行距留白 $percent%';
}

String _layoutSummary(BuildContext context, FrostedSettings settings) {
  final tablet = switch (settings.tabletLayout) {
    TabletLayout.auto => '跟随屏幕',
    TabletLayout.tablet => '总是平板',
    TabletLayout.phone => '总是手机',
  };
  final dock = settings.isM3 ? 'M3 底栏' : settings.dockLayout.label;
  return '$tablet · $dock · ${settings.topBarHidesOnScroll ? '顶栏自动隐藏' : '顶栏常驻'}';
}

String _browseSummary(FrostedSettings settings) {
  final abstract = settings.showThreadAbstract ? '带摘要' : '无摘要';
  final image = settings.hideMedia
      ? '无图模式'
      : '预览图${settings.feedImageSize.label}';
  return '$image · $abstract · ${settings.showSingleLineTitle ? '单行标题' : '多行标题'}';
}

String _interactionSummary(FrostedSettings settings) {
  final parts = <String>[
    if (settings.confirmBeforeLike) '点赞确认',
    if (settings.incognitoMode) '无痕浏览',
    if (settings.smartTextLinks) '智能外链',
    if (settings.clipboardQuickJump) '剪贴板快跳',
  ];
  return parts.isEmpty ? '动态与评论区默认行为 · 快捷操作' : parts.join(' · ');
}

String _noticeSummary(NoticeCenter center, FrostedSettings settings) {
  final enabled = <String>[
    if (settings.notifyReplies) '回复',
    if (settings.notifyLikes) '点赞',
    if (settings.notifyAt) '@提到',
  ];
  final unread = center.unreadCount;
  final prefix = unread > 0 ? '$unread 条未读 · ' : '';
  final kinds = enabled.isEmpty ? '全部提醒已关闭' : enabled.join(' / ');
  return '$prefix$kinds · ${settings.notifyInterval.label}';
}

String _updateSummary(FrostedUpdater updater) {
  if (updater.checking) return '正在检查更新…';
  if (updater.hasUpdate) return '发现新版本 v${updater.latest!.version} · 下载管理';
  if (updater.currentVersion.isEmpty) return '检查更新 · 下载管理 · GitHub 发布页';
  return '当前版本 v${updater.currentVersion} · 检查更新与下载管理';
}

String _backgroundSummary(FrostedSettings settings) {
  if (!storedImageExists(settings.backgroundImagePath)) {
    return '未设置 · 全局背景图、模糊与 Monet 取色';
  }
  final blur = '已设置 · 模糊 ${settings.backgroundBlur}';
  if (!settings.backgroundMonet) return blur;
  return settings.backgroundSeed != 0 ? '$blur · Monet 取色' : '$blur · 取色中';
}
