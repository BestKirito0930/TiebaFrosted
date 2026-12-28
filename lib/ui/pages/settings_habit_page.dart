import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../nav.dart';
import '../pages/sticker_manage_page.dart';
import '../widgets/common.dart';
import '../widgets/segmented_capsule.dart';

/// 互动与习惯：默认排序、快捷操作、隐私、风险提示与表情管理。
class SettingsHabitPage extends StatelessWidget {
  const SettingsHabitPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();

    return FrostedPage(
      title: '互动与习惯',
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          if (settings.hasFeedEntry) ...[
            const FrostedSectionTitle('动态默认页'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: FrostedCard(
                child: FrostedSegmentedControl<int>(
                  value: settings.defaultFeedTab,
                  onChanged: settings.setDefaultFeedTab,
                  segments: const [(0, '推荐'), (1, '关注'), (2, '热榜')],
                ),
              ),
            ),
          ],
          const FrostedSectionTitle('吧内默认排序'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FrostedCard(
              child: FrostedSegmentedControl<int>(
                value: settings.defaultSortType,
                onChanged: settings.setDefaultSortType,
                segments: const [(0, '最新回复'), (1, '最新发布'), (2, '吧内热门')],
              ),
            ),
          ),
          const FrostedSectionTitle('评论区默认排序'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FrostedCard(
              child: FrostedSegmentedControl<int>(
                value: settings.commentDefaultSort,
                onChanged: settings.setCommentDefaultSort,
                segments: _commentSortSegments,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: Text(
              '进入帖子时楼层按这个顺序排列，帖子内底栏仍可随时临时切换。',
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
          ),
          const FrostedSectionTitle('互动与偏好'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.heart, size: 20),
                title: const Text('点赞前二次确认'),
                subtitle: const Text('防止滑动信息流误触点赞'),
                trailing: Switch(
                  value: settings.confirmBeforeLike,
                  onChanged: settings.setConfirmBeforeLike,
                ),
                onPressed: () =>
                    settings.setConfirmBeforeLike(!settings.confirmBeforeLike),
              ),
              if (settings.hasFeedEntry)
                FrostedListRow(
                  leading: const GlyphIcon(ActionGlyphs.refresh, size: 20),
                  title: const Text('推荐页自动刷新'),
                  subtitle: Text(
                    settings.feedAutoRefresh == FeedAutoRefresh.off
                        ? '关闭（沿用本地快照，仅手动刷新）'
                        : settings.feedAutoRefresh == FeedAutoRefresh.always
                        ? '每次打开或切回前台时自动刷新'
                        : '${settings.feedAutoRefresh.label}后重新打开时自动刷新',
                  ),
                  trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                  onPressed: () => _pickFeedAutoRefresh(context, settings),
                ),
              if (settings.hasFeedEntry)
                FrostedListRow(
                  leading: const GlyphIcon(ActionGlyphs.arrowForward, size: 20),
                  title: const Text('左右滑动切换动态页'),
                  subtitle: const Text('在推荐、关注、热榜之间横滑切换'),
                  trailing: Switch(
                    value: settings.swipeSwitchFeed,
                    onChanged: settings.setSwipeSwitchFeed,
                  ),
                  onPressed: () =>
                      settings.setSwipeSwitchFeed(!settings.swipeSwitchFeed),
                ),
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.incognito, size: 20),
                title: const Text('无痕浏览模式'),
                subtitle: const Text('开启后不再记录进吧、看帖、阅读进度与搜索历史'),
                trailing: Switch(
                  value: settings.incognitoMode,
                  onChanged: settings.setIncognitoMode,
                ),
                onPressed: () =>
                    settings.setIncognitoMode(!settings.incognitoMode),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.bookmark, size: 20),
                title: const Text('收藏进贴默认只看楼主'),
                subtitle: const Text('从收藏夹打开帖子时默认开启只看楼主（默认关闭）'),
                trailing: Switch(
                  value: settings.storeDefaultSeeLz,
                  onChanged: settings.setStoreDefaultSeeLz,
                ),
                onPressed: () =>
                    settings.setStoreDefaultSeeLz(!settings.storeDefaultSeeLz),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.link, size: 20),
                title: const Text('剪贴板贴吧链接快跳'),
                subtitle: const Text('切回应用时识别剪贴板里的帖子 / 贴吧 / 用户链接并提示直达'),
                trailing: Switch(
                  value: settings.clipboardQuickJump,
                  onChanged: settings.setClipboardQuickJump,
                ),
                onPressed: () => settings.setClipboardQuickJump(
                  !settings.clipboardQuickJump,
                ),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.openExternal, size: 20),
                title: const Text('智能识别正文外链与 B站 BV/av 号'),
                subtitle: const Text('将纯文本中的网址及 B站视频号渲染为可点击链接'),
                trailing: Switch(
                  value: settings.smartTextLinks,
                  onChanged: settings.setSmartTextLinks,
                ),
                onPressed: () =>
                    settings.setSmartTextLinks(!settings.smartTextLinks),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.info, size: 20),
                title: const Text('发贴回贴风险提示'),
                subtitle: const Text('提交前提示第三方客户端的风险，可一键改用官方客户端'),
                trailing: Switch(
                  value: settings.postOrReplyWarning,
                  onChanged: settings.setPostOrReplyWarning,
                ),
                onPressed: () => settings.setPostOrReplyWarning(
                  !settings.postOrReplyWarning,
                ),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.info, size: 20),
                title: const Text('发私信风险提示'),
                subtitle: const Text('发送前提示第三方客户端的风险，可一键改用官方客户端'),
                trailing: Switch(
                  value: settings.privateMessageWarning,
                  onChanged: settings.setPrivateMessageWarning,
                ),
                onPressed: () => settings.setPrivateMessageWarning(
                  !settings.privateMessageWarning,
                ),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.people, size: 20),
                title: const Text('长按底栏「我的」快速切号'),
                subtitle: const Text('在底栏头像上长按直接切换账号'),
                trailing: Switch(
                  value: settings.quickSwitchAccount,
                  onChanged: settings.setQuickSwitchAccount,
                ),
                onPressed: () => settings.setQuickSwitchAccount(
                  !settings.quickSwitchAccount,
                ),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.person, size: 20),
                title: const Text('底栏「我的」显示头像'),
                subtitle: const Text('用当前账号头像替换「我的」图标'),
                trailing: Switch(
                  value: settings.profileTabAvatar,
                  onChanged: settings.setProfileTabAvatar,
                ),
                onPressed: () =>
                    settings.setProfileTabAvatar(!settings.profileTabAvatar),
              ),
            ],
          ),
          const FrostedSectionTitle('图片上传水印'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FrostedCard(
              child: FrostedSegmentedControl<int>(
                value: settings.picWatermarkType,
                onChanged: settings.setPicWatermarkType,
                segments: const [(0, '无水印'), (1, '用户名'), (2, '贴吧名')],
              ),
            ),
          ),
          const FrostedSectionTitle('自定义表情包'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.emoji, size: 20),
                title: const Text('管理本地表情包分组'),
                subtitle: const Text('从相册批量导入，在回复与私信面板直接选用'),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () => pushPage(context, const StickerManagePage()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

const List<(int, String)> _commentSortSegments = [
  (0, '正序'),
  (1, '倒序'),
  (2, '最热'),
];

Future<void> _pickFeedAutoRefresh(
  BuildContext context,
  FrostedSettings settings,
) async {
  final picked = await showFrostedChoices<FeedAutoRefresh>(
    context,
    title: '推荐页自动刷新',
    choices: [
      for (final option in FeedAutoRefresh.values)
        FrostedChoice(
          value: option,
          label: option.label,
          selected: option == settings.feedAutoRefresh,
        ),
    ],
  );
  if (picked == null) return;
  await settings.setFeedAutoRefresh(picked);
}
