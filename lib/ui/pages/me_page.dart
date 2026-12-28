import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/repo.dart';
import '../../data/settings.dart';
import '../../data/store.dart';
import '../../data/tab_cache.dart';
import '../avatar_actions.dart';
import '../chrome.dart';
import '../nav.dart';
import '../routes.dart';
import 'offline_threads_page.dart';
import '../theme.dart';
import '../widgets/avatar_palette.dart';
import '../widgets/common.dart';
import '../widgets/glass_panel.dart';
import '../widgets/glyphs.dart';
import '../widgets/me_aura.dart';
import '../widgets/profile_header.dart';
import '../widgets/refresh.dart';
import '../widgets/remote_image.dart';
import '../widgets/sex_badge.dart';

/// 「我的」主标签页：已登录使用折叠头展示个人资料与功能分组，未登录提供登录引导与本地能力入口。
class MePage extends StatefulWidget {
  const MePage({super.key});

  @override
  State<MePage> createState() => _MePageState();
}

class _MePageState extends State<MePage> {
  TiebaUser? _profile;
  bool _loading = false;

  /// 头像取到的主色；为空时用主题强调色兜底。
  Color? _avatarSeed;
  String _seedPortrait = '';

  /// 顶部光晕盒子的几何（相对内容顶部）：布局后量一次资料卡实际下沿，
  /// 让光晕从屏幕上沿铺到卡片下沿再收尾。
  final GlobalKey _layoutKey = GlobalKey();
  final GlobalKey _cardKey = GlobalKey();
  double? _auraTop;
  double? _auraHeight;

  String get _accountKey => context.read<FrostedStore>().activeUid ?? 'guest';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (context.read<FrostedStore>().isLoggedIn) {
        unawaited(_restoreOrLoadProfile());
      }
    });
  }

  Future<void> _restoreOrLoadProfile() async {
    final cached = await TabSnapshotCache.instance.readMeProfile(_accountKey);
    if (!mounted) return;
    if (cached != null) {
      setState(() {
        _profile = cached;
        _loading = false;
      });
      return;
    }
    await _loadProfile();
  }

  Future<void> _loadProfile() async {
    final repo = context.read<TiebaRepo>();
    if (!repo.isLoggedIn) return;
    setState(() => _loading = true);
    try {
      final res = await repo.getUserProfile();
      if (!mounted) return;
      setState(() {
        _profile = res.user;
        _loading = false;
      });
      unawaited(TabSnapshotCache.instance.saveMeProfile(_accountKey, res.user));
    } on Object {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// 头像一换（换账号 / 改了资料）就重新取一次主色。
  ///
  /// 命中缓存时同步落值，本次 build 就能用上，不会先闪一下主题色；
  /// 没命中则先按主题色画，取色回来后再 setState 换成头像的颜色。
  void _syncAvatarSeed(String portrait) {
    if (_seedPortrait == portrait) return;
    _seedPortrait = portrait;
    final cached = AvatarPaletteCache.instance.peek(portrait);
    if (cached != null) {
      _avatarSeed = cached;
      return;
    }
    _avatarSeed = null;
    unawaited(
      AvatarPaletteCache.instance.colorFor(portrait).then((color) {
        if (!mounted || color == null || _seedPortrait != portrait) return;
        setState(() => _avatarSeed = color);
      }),
    );
  }

  /// 量出资料卡的实际下沿，把光晕钉在「屏幕上沿 → 卡片下沿 + 收尾」这一段。
  ///
  /// 内容不满一屏时页面是垂直居中的，卡片位置不由固定留白决定，只能布局后量。
  /// 量到之前先用估算值画一帧，两者只差几个 dp，而光晕底部本来就淡到看不见。
  void _scheduleAuraMeasure({
    required double viewportHeight,
    required double topInset,
    required double bottomInset,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final stack = _layoutKey.currentContext?.findRenderObject();
      final card = _cardKey.currentContext?.findRenderObject();
      if (stack is! RenderBox || card is! RenderBox) return;
      if (!stack.hasSize || !card.hasSize) return;
      final contentHeight = stack.size.height;
      final cardHeight = card.size.height;
      if (contentHeight <= 0 || cardHeight <= 0) return;
      final chrome = topInset + 16 + bottomInset + 16;
      final gap = math.max(0.0, (viewportHeight - chrome - contentHeight) / 2);
      final top = -(topInset + 16 + gap);
      final height = -top + cardHeight + MeAura.tailExtent;
      if (_auraTop != null &&
          (top - _auraTop!).abs() < 0.5 &&
          (height - _auraHeight!).abs() < 0.5) {
        return;
      }
      setState(() {
        _auraTop = top;
        _auraHeight = height;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final (
      :isLoggedIn,
      :accUid,
      :accDisplayName,
      :accPortrait,
      :accountsCount,
    ) = context
        .select<
          FrostedStore,
          ({
            bool isLoggedIn,
            String accUid,
            String accDisplayName,
            String accPortrait,
            int accountsCount,
          })
        >((s) {
          final acc = s.currentAccount;
          return (
            isLoggedIn: s.isLoggedIn,
            accUid: acc?.uid ?? '',
            accDisplayName: acc?.displayName ?? '',
            accPortrait: acc?.portrait ?? '',
            accountsCount: s.accounts.length,
          );
        });
    final chrome = context.read<ChromeController>();

    if (!isLoggedIn) {
      return _GuestMeView(chrome: chrome);
    }

    final user = _profile;
    final displayName = user?.displayName.isNotEmpty == true
        ? user!.displayName
        : accDisplayName;
    final avatar = user?.portrait.isNotEmpty == true
        ? user!.portrait
        : accPortrait;
    final uid = int.tryParse(accUid) ?? user?.id ?? 0;
    final topInset = MediaQuery.paddingOf(context).top;
    final dockInset = shellBottomInset(context);
    final scheme = context.colorScheme;
    final incognitoMode = context.select<FrostedSettings, bool>(
      (s) => s.incognitoMode,
    );

    _syncAvatarSeed(avatar);
    final palette = AvatarPalette.fromSeed(
      _avatarSeed,
      fallback: scheme.primary,
    );

    final isM3 = context.isM3;
    if (isM3) {
      return PrismScaffold(
        bar: const ZeroAppBar(),
        body: ChromeScrollListener(
          onHiddenChanged: chrome.setHidden,
          enabled: context.select<FrostedSettings, bool>(
            (s) => s.chromeHidesOnScroll,
          ),
          child: FrostedRefresh(
            topInset: topInset + 12,
            onRefresh: _loadProfile,
            child: CustomScrollView(
              key: const ValueKey('me-page-scroll'),
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                M3CollapsingAppBarSliver(
                  title: '我的',
                  size: M3AppBarSize.large,
                  actions: [
                    IconButton(
                      onPressed: () => openSettings(context),
                      tooltip: '设置',
                      icon: const GlyphIcon(FrostedGlyphs.wrench, size: 22),
                    ),
                  ],
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(0, 4, 0, dockInset + 24),
                  sliver: SliverList.list(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: _ProfileCard(
                          key: _cardKey,
                          displayName: displayName,
                          sex: user?.sex ?? 0,
                          atUserName: user?.atUserName ?? '',
                          tbAge: user?.tbAge ?? '',
                          avatarUrl: avatar,
                          palette: palette,
                          onAvatarTap: avatar.isEmpty
                              ? null
                              : () => openAvatarViewer(
                                  context,
                                  portrait: avatar,
                                ),
                          onAvatarLongPress: () async {
                            final next = await changeAvatar(context);
                            if (next == null || !mounted) return;
                            unawaited(_loadProfile());
                          },
                          onEdit: user == null
                              ? null
                              : () async {
                                  await openEditProfile(context, user: user);
                                  if (mounted) unawaited(_loadProfile());
                                },
                          stats: [
                            _ProfileStat(
                              label: '关注',
                              value: formatCount(user?.concernNum ?? 0),
                              onTap: () => openFollowList(
                                context,
                                uid: uid,
                                title: '我的关注',
                              ),
                            ),
                            _ProfileStat(
                              label: '粉丝',
                              value: formatCount(user?.fansNum ?? 0),
                              onTap: () => openFollowList(
                                context,
                                uid: uid,
                                isFans: true,
                                title: '我的粉丝',
                              ),
                            ),
                            _ProfileStat(
                              label: '贴吧',
                              value: formatCount(user?.myLikeNum ?? 0),
                              onTap: () => openUserLikeForum(
                                context,
                                uid: uid,
                                title: '我关注的吧',
                              ),
                            ),
                            _ProfileStat(
                              label: '帖子',
                              value: formatCount(user?.postNum ?? 0),
                              onTap: () => openUserPost(
                                context,
                                uid: uid,
                                title: '我的帖子',
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (incognitoMode)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(14, 10, 14, 0),
                          child: _IncognitoBanner(),
                        ),
                      if (_loading && user == null)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: FrostedLoading(),
                        ),
                      const FrostedSectionTitle('我的内容'),
                      FrostedSettingsGroup(
                        children: [
                          FrostedListRow(
                            leading: const GlyphIcon(
                              FrostedGlyphs.bookmark,
                              size: 19,
                            ),
                            title: const Text('我的收藏'),
                            trailing: const GlyphIcon(
                              Glyphs.chevronForward,
                              size: 16,
                            ),
                            onPressed: () => openThreadStore(context),
                          ),
                          FrostedListRow(
                            leading: const GlyphIcon(
                              FrostedGlyphs.clock,
                              size: 19,
                            ),
                            title: const Text('浏览历史'),
                            trailing: const GlyphIcon(
                              Glyphs.chevronForward,
                              size: 16,
                            ),
                            onPressed: () => openHistory(context),
                          ),
                          FrostedListRow(
                            leading: const GlyphIcon(
                              FrostedGlyphs.draft,
                              size: 19,
                            ),
                            title: const Text('草稿箱'),
                            trailing: const GlyphIcon(
                              Glyphs.chevronForward,
                              size: 16,
                            ),
                            onPressed: () => openDrafts(context),
                          ),
                          FrostedListRow(
                            leading: const GlyphIcon(
                              FrostedGlyphs.download,
                              size: 19,
                            ),
                            title: const Text('离线缓存'),
                            trailing: const GlyphIcon(
                              Glyphs.chevronForward,
                              size: 16,
                            ),
                            onPressed: () => pushPage(
                              context,
                              const OfflineThreadsPage(),
                            ),
                          ),
                          FrostedListRow(
                            leading: const GlyphIcon(
                              FrostedGlyphs.calendarCheck,
                              size: 19,
                            ),
                            title: const Text('一键签到'),
                            trailing: const GlyphIcon(
                              Glyphs.chevronForward,
                              size: 16,
                            ),
                            onPressed: () => openSettingsOkSign(context),
                          ),
                        ],
                      ),
                      const FrostedSectionTitle('账号与设置'),
                      FrostedSettingsGroup(
                        children: [
                          FrostedListRow(
                            leading: const GlyphIcon(
                              FrostedGlyphs.person,
                              size: 19,
                            ),
                            title: const Text('多账号管理'),
                            subtitle: Text('已保存 $accountsCount 个账号'),
                            trailing: const GlyphIcon(
                              Glyphs.chevronForward,
                              size: 16,
                            ),
                            onPressed: () => openSettingsAccount(context),
                          ),
                          FrostedListRow(
                            leading: const GlyphIcon(
                              FrostedGlyphs.palette,
                              size: 19,
                            ),
                            title: const Text('主题与外观'),
                            trailing: const GlyphIcon(
                              Glyphs.chevronForward,
                              size: 16,
                            ),
                            onPressed: () => openSettingsTheme(context),
                          ),
                          FrostedListRow(
                            leading: const GlyphIcon(
                              FrostedGlyphs.shield,
                              size: 19,
                            ),
                            title: const Text('屏蔽规则'),
                            trailing: const GlyphIcon(
                              Glyphs.chevronForward,
                              size: 16,
                            ),
                            onPressed: () => openSettingsBlock(context),
                          ),
                          FrostedListRow(
                            leading: const GlyphIcon(
                              FrostedGlyphs.wrench,
                              size: 19,
                            ),
                            title: const Text('全部设置'),
                            trailing: const GlyphIcon(
                              Glyphs.chevronForward,
                              size: 16,
                            ),
                            onPressed: () => openSettings(context),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return PrismScaffold(
      bar: const ZeroAppBar(),
      body: ChromeScrollListener(
        onHiddenChanged: chrome.setHidden,
        enabled: context.select<FrostedSettings, bool>(
          (s) => s.chromeHidesOnScroll,
        ),
        child: FrostedRefresh(
          topInset: topInset + 12,
          onRefresh: _loadProfile,
          child: LayoutBuilder(
            builder: (context, viewport) {
              _scheduleAuraMeasure(
                viewportHeight: viewport.maxHeight,
                topInset: topInset,
                bottomInset: dockInset,
              );
              final auraTop = _auraTop ?? -(topInset + 16);
              final auraHeight = _auraHeight ?? (topInset + 16 + 216);
              return SingleChildScrollView(
                key: const ValueKey('me-page-scroll'),
                physics: const AlwaysScrollableScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: viewport.maxHeight),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      14,
                      topInset + 16,
                      14,
                      dockInset + 16,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Stack(
                          key: _layoutKey,
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              left: 0,
                              right: 0,
                              top: auraTop,
                              height: auraHeight,
                              // 横向铺满内容区：OverflowBox 把光晕拉开到内容区全宽
                              // （平板有侧栏时就是侧栏右边那一块），避免在内容列
                              // 边缘切出一条硬边。
                              child: OverflowBox(
                                alignment: Alignment.topCenter,
                                minWidth: viewport.maxWidth,
                                maxWidth: viewport.maxWidth,
                                child: MeAura(
                                  palette: palette,
                                  // iOS 保守绘制时靠这个底色收口（不起 ShaderMask 图层）。
                                  fadeTo: SurfaceLevel.page.colorOf(scheme),
                                ),
                              ),
                            ),
                            Column(
                              key: const ValueKey('me-page-content'),
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  child: _ProfileCard(
                                    key: _cardKey,
                                    displayName: displayName,
                                    sex: user?.sex ?? 0,
                                    atUserName: user?.atUserName ?? '',
                                    tbAge: user?.tbAge ?? '',
                                    avatarUrl: avatar,
                                    palette: palette,
                                    onAvatarTap: avatar.isEmpty
                                        ? null
                                        : () => openAvatarViewer(
                                            context,
                                            portrait: avatar,
                                          ),
                                    onAvatarLongPress: () async {
                                      final next = await changeAvatar(context);
                                      if (next == null || !mounted) return;
                                      unawaited(_loadProfile());
                                    },
                                    onEdit: user == null
                                        ? null
                                        : () async {
                                            await openEditProfile(
                                              context,
                                              user: user,
                                            );
                                            // 编辑页里可能只换了头像没点保存，
                                            // 回来一律刷一次资料最稳。
                                            if (mounted) {
                                              unawaited(_loadProfile());
                                            }
                                          },
                                    stats: [
                                      _ProfileStat(
                                        label: '关注',
                                        value: formatCount(
                                          user?.concernNum ?? 0,
                                        ),
                                        onTap: () => openFollowList(
                                          context,
                                          uid: uid,
                                          title: '我的关注',
                                        ),
                                      ),
                                      _ProfileStat(
                                        label: '粉丝',
                                        value: formatCount(user?.fansNum ?? 0),
                                        onTap: () => openFollowList(
                                          context,
                                          uid: uid,
                                          isFans: true,
                                          title: '我的粉丝',
                                        ),
                                      ),
                                      _ProfileStat(
                                        label: '贴吧',
                                        value: formatCount(
                                          user?.myLikeNum ?? 0,
                                        ),
                                        onTap: () => openUserLikeForum(
                                          context,
                                          uid: uid,
                                          title: '我关注的吧',
                                        ),
                                      ),
                                      _ProfileStat(
                                        label: '帖子',
                                        value: formatCount(user?.postNum ?? 0),
                                        onTap: () => openUserPost(
                                          context,
                                          uid: uid,
                                          title: '我的帖子',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (incognitoMode)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 10),
                                    child: _IncognitoBanner(),
                                  ),
                                if (_loading && user == null)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 8),
                                    child: FrostedLoading(),
                                  ),
                                const FrostedSectionTitle('我的内容'),
                                FrostedSettingsGroup(
                                  fill: _groupFill(scheme),
                                  children: [
                                    FrostedListRow(
                                      leading: const GlyphIcon(
                                        FrostedGlyphs.bookmark,
                                        size: 19,
                                      ),
                                      title: const Text('我的收藏'),
                                      trailing: const GlyphIcon(
                                        Glyphs.chevronForward,
                                        size: 16,
                                      ),
                                      onPressed: () => openThreadStore(context),
                                    ),
                                    FrostedListRow(
                                      leading: const GlyphIcon(
                                        FrostedGlyphs.clock,
                                        size: 19,
                                      ),
                                      title: const Text('浏览历史'),
                                      trailing: const GlyphIcon(
                                        Glyphs.chevronForward,
                                        size: 16,
                                      ),
                                      onPressed: () => openHistory(context),
                                    ),
                                    FrostedListRow(
                                      leading: const GlyphIcon(
                                        FrostedGlyphs.draft,
                                        size: 19,
                                      ),
                                      title: const Text('草稿箱'),
                                      trailing: const GlyphIcon(
                                        Glyphs.chevronForward,
                                        size: 16,
                                      ),
                                      onPressed: () => openDrafts(context),
                                    ),
                                    FrostedListRow(
                                      leading: const GlyphIcon(
                                        FrostedGlyphs.download,
                                        size: 19,
                                      ),
                                      title: const Text('离线缓存'),
                                      trailing: const GlyphIcon(
                                        Glyphs.chevronForward,
                                        size: 16,
                                      ),
                                      onPressed: () => pushPage(
                                        context,
                                        const OfflineThreadsPage(),
                                      ),
                                    ),
                                    FrostedListRow(
                                      leading: const GlyphIcon(
                                        FrostedGlyphs.calendarCheck,
                                        size: 19,
                                      ),
                                      title: const Text('一键签到'),
                                      trailing: const GlyphIcon(
                                        Glyphs.chevronForward,
                                        size: 16,
                                      ),
                                      onPressed: () =>
                                          openSettingsOkSign(context),
                                    ),
                                  ],
                                ),
                                const FrostedSectionTitle('账号与设置'),
                                FrostedSettingsGroup(
                                  fill: _groupFill(scheme),
                                  children: [
                                    FrostedListRow(
                                      leading: const GlyphIcon(
                                        FrostedGlyphs.person,
                                        size: 19,
                                      ),
                                      title: const Text('多账号管理'),
                                      subtitle: Text('已保存 $accountsCount 个账号'),
                                      trailing: const GlyphIcon(
                                        Glyphs.chevronForward,
                                        size: 16,
                                      ),
                                      onPressed: () =>
                                          openSettingsAccount(context),
                                    ),
                                    FrostedListRow(
                                      leading: const GlyphIcon(
                                        FrostedGlyphs.palette,
                                        size: 19,
                                      ),
                                      title: const Text('主题与外观'),
                                      trailing: const GlyphIcon(
                                        Glyphs.chevronForward,
                                        size: 16,
                                      ),
                                      onPressed: () =>
                                          openSettingsTheme(context),
                                    ),
                                    FrostedListRow(
                                      leading: const GlyphIcon(
                                        FrostedGlyphs.shield,
                                        size: 19,
                                      ),
                                      title: const Text('屏蔽规则'),
                                      trailing: const GlyphIcon(
                                        Glyphs.chevronForward,
                                        size: 16,
                                      ),
                                      onPressed: () =>
                                          openSettingsBlock(context),
                                    ),
                                    FrostedListRow(
                                      leading: const GlyphIcon(
                                        FrostedGlyphs.wrench,
                                        size: 19,
                                      ),
                                      title: const Text('全部设置'),
                                      trailing: const GlyphIcon(
                                        Glyphs.chevronForward,
                                        size: 16,
                                      ),
                                      onPressed: () => openSettings(context),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 分组卡片的底色：一层很浅的微透玻璃，压在浅灰底色上不抢阅读。
///
/// 光晕在资料卡下沿就收掉了，这里只留一层中性半透明底，
/// 不会把彩色模糊一直带到列表里。
Color _groupFill(ColorScheme scheme) {
  final dark = scheme.brightness == Brightness.dark;
  return dark
      ? scheme.surfaceContainerHigh.withValues(alpha: 0.62)
      : scheme.surfaceBright.withValues(alpha: 0.74);
}

/// 主页头部的「液态玻璃」一体化名片：头像、昵称、@用户名、吧龄与四项计数。
///
/// 卡片本身是半透明磨砂玻璃 + 边缘镜面高光，背后那层头像取色光晕会柔和地
/// 透出来；文字仍然是 `onSurface`，在浅色玻璃上保持对比度。
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    super.key,
    required this.displayName,
    required this.sex,
    required this.atUserName,
    required this.tbAge,
    required this.avatarUrl,
    required this.palette,
    required this.stats,
    this.onEdit,
    this.onAvatarTap,
    this.onAvatarLongPress,
  });

  final String displayName;

  /// 1=男、2=女，其它值不显示性别标识。
  final int sex;
  final String atUserName;
  final String tbAge;
  final String avatarUrl;
  final AvatarPalette palette;
  final List<_ProfileStat> stats;
  final VoidCallback? onEdit;

  /// 点头像看大图（走图片查看器，可缩放、可保存）。
  final VoidCallback? onAvatarTap;

  /// 长按头像直接换：相册 → 裁方 → 上传，不用先进编辑资料页。
  final VoidCallback? onAvatarLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final age = tbAge.trim();
    final ageText = age.isEmpty ? '' : (age.endsWith('年') ? age : '$age年');

    final isM3 = context.isM3;
    final cardContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          Row(
            children: [
              _HaloAvatar(
                url: avatarUrl,
                size: 64,
                palette: palette,
                onTap: onAvatarTap,
                onLongPress: onAvatarLongPress,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.title3
                                .of(context)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        // 昵称后面跟一枚性别药丸；未设置性别时这里什么都不占位。
                        if (SexBadge.supports(sex)) ...[
                          const SizedBox(width: 6),
                          SexBadge(sex: sex, size: 12),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (atUserName.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: ShapeDecoration(
                              // 药丸也走同一层玻璃：比卡片再亮一档，压在头像色上不会糊。
                              color: dark
                                  ? scheme.surfaceContainerHighest.withValues(
                                      alpha: 0.34,
                                    )
                                  : const Color(
                                      0xFFFFFFFF,
                                    ).withValues(alpha: 0.52),
                              shape: AppShape.full,
                            ),
                            child: Text(
                              atUserName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        if (ageText.isNotEmpty)
                          Flexible(
                            child: Text(
                              '吧龄 $ageText',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onEdit != null) ...[
                const SizedBox(width: 8),
                FrostedTapSurface(
                  onPressed: onEdit,
                  pill: true,
                  fill: dark
                      ? scheme.surfaceContainerHighest.withValues(alpha: 0.34)
                      : const Color(0xFFFFFFFF).withValues(alpha: 0.46),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: GlyphIcon(
                      FrostedGlyphs.edit,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, thickness: 1),
          Row(
            children: [
              for (final stat in stats)
                Expanded(
                  child: _StatButton(
                    label: stat.label,
                    value: stat.value,
                    onTap: stat.onTap,
                  ),
                ),
            ],
          ),
        ],
    );
    if (isM3) {
      if (context.m3Glass.isFull) {
        return M3GlassSurface(
          tier: M3GlassTier.chrome,
          baseColor: scheme.surfaceContainerHigh,
          baseAlpha: dark ? 0.78 : 0.80,
          baseSigma: 16.0,
          borderRadius: BorderRadius.circular(context.corner(M3Corner.lg)),
          borderEdges: M3GlassBorderEdges.all,
          grouped: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: cardContent,
          ),
        );
      }
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        decoration: ShapeDecoration(
          color: scheme.surfaceContainerHigh,
          shape: styleShape(
            context,
            M3Corner.lg,
            side: m3ReadingBorderSide(
              context,
              fill: scheme.surfaceContainerHigh,
            ),
          ),
        ),
        child: cardContent,
      );
    }
    return GlassPanel(
      radius: AppCorner.xxl,
      accent: palette.seed,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      shadows: [
        BoxShadow(
          color: palette.variant(saturation: 0.5, alpha: dark ? 0.26 : 0.10),
          blurRadius: 36,
          offset: const Offset(0, 12),
        ),
      ],
      child: cardContent,
    );
  }
}

/// 头像：外圈一圈同色系柔光（两层，内紧外松）+ 一道浅色描边，
/// 让头像从玻璃卡片里「浮」起来，同时和顶部光晕是同一个颜色。
class _HaloAvatar extends StatelessWidget {
  const _HaloAvatar({
    required this.url,
    required this.size,
    required this.palette,
    this.onTap,
    this.onLongPress,
  });

  final String url;
  final double size;
  final AvatarPalette palette;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final dark = context.colorScheme.brightness == Brightness.dark;
    final halo = palette.variant(
      saturation: dark ? 0.68 : 0.58,
      value: dark ? 0.86 : 0.92,
    );
    final avatar = Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.10 : 0.70),
        border: Border.all(
          color: const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.16 : 0.80),
        ),
        boxShadow: [
          BoxShadow(
            color: halo.withValues(alpha: dark ? 0.42 : 0.34),
            blurRadius: 14,
          ),
          BoxShadow(
            color: halo.withValues(alpha: dark ? 0.26 : 0.20),
            blurRadius: 30,
            spreadRadius: 4,
          ),
        ],
      ),
      child: Avatar(url: url, size: size - 4),
    );
    if (onTap == null && onLongPress == null) return avatar;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: avatar,
    );
  }
}

class _ProfileStat {
  const _ProfileStat({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
}

class _StatButton extends StatelessWidget {
  const _StatButton({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return FrostedTapSurface(
      onPressed: onTap,
      radius: context.corner(AppCorner.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: AppTextStyle.headline
                  .of(context)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _IncognitoBanner extends StatelessWidget {
  const _IncognitoBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return FrostedCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          GlyphIcon(FrostedGlyphs.shield, size: 18, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '无痕浏览已开启 · 不记录浏览与搜索历史',
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: scheme.onSurface),
            ),
          ),
          TextButton(
            onPressed: () =>
                context.read<FrostedSettings>().setIncognitoMode(false),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

class _GuestMeView extends StatelessWidget {
  const _GuestMeView({required this.chrome});

  final ChromeController chrome;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return PrismScaffold(
      bar: FrostedAppBar(
        bindChrome: true,
        title: Text(
          '我的',
          style: AppTextStyle.title2
              .of(context)
              .copyWith(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            onPressed: () => openSettings(context),
            tooltip: '设置',
            icon: const GlyphIcon(FrostedGlyphs.wrench, size: 20),
          ),
        ],
      ),
      body: ChromeScrollListener(
        onHiddenChanged: chrome.setHidden,
        enabled: context.select<FrostedSettings, bool>(
          (s) => s.chromeHidesOnScroll,
        ),
        child: LayoutBuilder(
          builder: (context, viewport) => SingleChildScrollView(
            key: const ValueKey('guest-me-page-scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: viewport.maxHeight),
              child: Padding(
                padding: EdgeInsets.only(
                  top: context.appBarInset + 16,
                  bottom: shellBottomInset(context) + 16,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      key: const ValueKey('guest-me-page-content'),
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: FrostedCard(
                            child: Column(
                              children: [
                                const SizedBox(height: 8),
                                GlyphIcon(
                                  FrostedGlyphs.person,
                                  size: 42,
                                  color: scheme.primary,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  '欢迎使用 TiebaFrosted',
                                  style: AppTextStyle.title3
                                      .of(context)
                                      .copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '纯净贴吧体验，支持网页登录、Cookie 登录、多账号切换与一键全签',
                                  textAlign: TextAlign.center,
                                  style: AppTextStyle.footnote
                                      .of(context)
                                      .copyWith(color: scheme.onSurfaceVariant),
                                ),
                                const SizedBox(height: 14),
                                SizedBox(
                                  width: 180,
                                  child: FilledButton(
                                    onPressed: () => openLogin(context),
                                    child: const Text('登录贴吧'),
                                  ),
                                ),
                                const SizedBox(height: 6),
                              ],
                            ),
                          ),
                        ),
                        const FrostedSectionTitle('本地能力'),
                        FrostedSettingsGroup(
                          children: [
                            FrostedListRow(
                              leading: const GlyphIcon(
                                FrostedGlyphs.clock,
                                size: 19,
                              ),
                              title: const Text('浏览历史'),
                              trailing: const GlyphIcon(
                                Glyphs.chevronForward,
                                size: 16,
                              ),
                              onPressed: () => openHistory(context),
                            ),
                            FrostedListRow(
                              leading: const GlyphIcon(
                                FrostedGlyphs.shield,
                                size: 19,
                              ),
                              title: const Text('屏蔽词与内容过滤'),
                              trailing: const GlyphIcon(
                                Glyphs.chevronForward,
                                size: 16,
                              ),
                              onPressed: () => openSettingsBlock(context),
                            ),
                            FrostedListRow(
                              leading: const GlyphIcon(
                                FrostedGlyphs.palette,
                                size: 19,
                              ),
                              title: const Text('主题与外观'),
                              trailing: const GlyphIcon(
                                Glyphs.chevronForward,
                                size: 16,
                              ),
                              onPressed: () => openSettingsTheme(context),
                            ),
                            FrostedListRow(
                              leading: const GlyphIcon(
                                FrostedGlyphs.wrench,
                                size: 19,
                              ),
                              title: const Text('全部设置'),
                              trailing: const GlyphIcon(
                                Glyphs.chevronForward,
                                size: 16,
                              ),
                              onPressed: () => openSettings(context),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
