import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../widgets/common.dart';

/// 浏览与显示：入口精简、信息流卡片、内容精简与图片策略。
class SettingsCustomPage extends StatelessWidget {
  const SettingsCustomPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();

    return FrostedPage(
      title: '浏览与显示',
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          const FrostedSectionTitle('入口精简'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.layout, size: 20),
                title: const Text('隐藏动态页入口'),
                subtitle: const Text('底栏收起「动态」格，推荐 / 关注 / 热榜信息流整格不再出现'),
                trailing: Switch(
                  value: settings.hideFeedEntry,
                  onChanged: settings.setHideFeedEntry,
                ),
                onPressed: () =>
                    settings.setHideFeedEntry(!settings.hideFeedEntry),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.comment, size: 20),
                title: const Text('隐藏回帖功能'),
                subtitle: const Text('帖内回复输入条、楼层回复按钮与「回复此楼」菜单全部收起，只看不写'),
                trailing: Switch(
                  value: settings.hideReplyComposer,
                  onChanged: settings.setHideReplyComposer,
                ),
                onPressed: () =>
                    settings.setHideReplyComposer(!settings.hideReplyComposer),
              ),
            ],
          ),
          const FrostedSectionTitle('信息流卡片'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.reading, size: 20),
                title: const Text('卡片左上显示吧名'),
                subtitle: Text(
                  settings.cardHeaderForumFirst
                      ? '左上吧名（点进贴吧）· 右上用户名胶囊（点进主页）'
                      : '左上用户名（点进主页）· 右上吧名胶囊（点进贴吧）',
                ),
                trailing: Switch(
                  value: settings.cardHeaderForumFirst,
                  onChanged: settings.setCardHeaderForumFirst,
                ),
                onPressed: () => settings.setCardHeaderForumFirst(
                  !settings.cardHeaderForumFirst,
                ),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.image, size: 20),
                title: const Text('信息流预览图大小'),
                subtitle: Text(
                  '当前：${settings.feedImageSize.label} · 紧凑 / 标准 / 大图',
                ),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () => _pickFeedImageSize(context, settings),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.list, size: 20),
                title: const Text('卡片显示正文摘要'),
                subtitle: const Text('信息流卡片在标题下展示一段帖子正文'),
                trailing: Switch(
                  value: settings.showThreadAbstract,
                  onChanged: settings.setShowThreadAbstract,
                ),
                onPressed: () => settings.setShowThreadAbstract(
                  !settings.showThreadAbstract,
                ),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.list, size: 20),
                title: const Text('单行显示帖子标题'),
                subtitle: const Text('长标题只占一行，超出部分省略'),
                trailing: Switch(
                  value: settings.showSingleLineTitle,
                  onChanged: settings.setShowSingleLineTitle,
                ),
                onPressed: () => settings.setShowSingleLineTitle(
                  !settings.showSingleLineTitle,
                ),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.forum, size: 20),
                title: const Text('首页显示「经过贴吧」'),
                subtitle: const Text('顶部横滑展示最近进过的吧'),
                trailing: Switch(
                  value: settings.homeShowHistoryForum,
                  onChanged: settings.setHomeShowHistoryForum,
                ),
                onPressed: () => settings.setHomeShowHistoryForum(
                  !settings.homeShowHistoryForum,
                ),
              ),
              FrostedListRow(
                leading: const GlyphIcon(Glyphs.eye, size: 20),
                title: const Text('已读帖子标题变灰'),
                subtitle: const Text('在信息流与吧内列表中弱化已经点开过的帖子标题'),
                trailing: Switch(
                  value: settings.dimReadThreads,
                  onChanged: settings.setDimReadThreads,
                ),
                onPressed: () =>
                    settings.setDimReadThreads(!settings.dimReadThreads),
              ),
            ],
          ),
          const FrostedSectionTitle('内容精简与图片'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.mediaSaver, size: 20),
                title: const Text('无图模式'),
                subtitle: const Text('列表与帖子正文不加载图片和视频'),
                trailing: Switch(
                  value: settings.hideMedia,
                  onChanged: settings.setHideMedia,
                ),
                onPressed: () => settings.setHideMedia(!settings.hideMedia),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.image, size: 20),
                title: const Text('默认加载原图'),
                subtitle: const Text('上传与看图时优先使用原图'),
                trailing: Switch(
                  value: settings.loadOriginImage,
                  onChanged: settings.setLoadOriginImage,
                ),
                onPressed: () =>
                    settings.setLoadOriginImage(!settings.loadOriginImage),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.comment, size: 20),
                title: const Text('隐藏帖子回复区'),
                subtitle: const Text('进入帖子详情时只看主楼正文'),
                trailing: Switch(
                  value: settings.hideReply,
                  onChanged: settings.setHideReply,
                ),
                onPressed: () => settings.setHideReply(!settings.hideReply),
              ),
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.account, size: 20),
                title: const Text('同时显示用户名与昵称'),
                subtitle: const Text('昵称照常占标题行，第二行开头用 @用户名 标出贴吧 ID'),
                trailing: Switch(
                  value: settings.showBothUsernameAndNickname,
                  onChanged: settings.setShowBothUsernameAndNickname,
                ),
                onPressed: () => settings.setShowBothUsernameAndNickname(
                  !settings.showBothUsernameAndNickname,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _pickFeedImageSize(
  BuildContext context,
  FrostedSettings settings,
) async {
  final picked = await showFrostedChoices<FeedImageSize>(
    context,
    title: '信息流预览图大小',
    choices: [
      for (final size in FeedImageSize.values)
        FrostedChoice(
          value: size,
          label: size.label,
          subtitle: switch (size) {
            FeedImageSize.compact => '更紧凑的缩略图，一屏看到更多帖子',
            FeedImageSize.standard => '默认尺寸，兼顾预览与浏览效率',
            FeedImageSize.large => '更大的卡片预览图，看图更直接',
          },
          selected: settings.feedImageSize == size,
        ),
    ],
  );
  if (picked == null) return;
  await settings.setFeedImageSize(picked);
}
