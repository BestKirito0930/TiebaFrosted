import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../widgets/common.dart';

/// 自定义显示设置页。
class SettingsCustomPage extends StatelessWidget {
  const SettingsCustomPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();

    return FrostedPage(
      title: '自定义显示',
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
                title: const Text('隐藏回帖功能'),
                subtitle: const Text('帖内回复输入条、楼层回复按钮与「回复此楼」菜单全部收起，只看不写'),
                trailing: Switch(
                  value: settings.hideReplyComposer,
                  onChanged: settings.setHideReplyComposer,
                ),
                onPressed: () => settings.setHideReplyComposer(
                  !settings.hideReplyComposer,
                ),
              ),
            ],
          ),
          const FrostedSectionTitle('内容精简'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                title: const Text('无图模式'),
                subtitle: const Text('列表与帖子正文不加载图片和视频'),
                trailing: Switch(
                  value: settings.hideMedia,
                  onChanged: settings.setHideMedia,
                ),
                onPressed: () => settings.setHideMedia(!settings.hideMedia),
              ),
              FrostedListRow(
                title: const Text('隐藏帖子回复区'),
                subtitle: const Text('进入帖子详情时只看主楼正文'),
                trailing: Switch(
                  value: settings.hideReply,
                  onChanged: settings.setHideReply,
                ),
                onPressed: () => settings.setHideReply(!settings.hideReply),
              ),
              FrostedListRow(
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
          // 「评论区样式」已经提到一级设置（设置 → 界面与外观 → 评论区样式），
          // 这里不再重复放一份，免得两处各调各的。
        ],
      ),
    );
  }
}
