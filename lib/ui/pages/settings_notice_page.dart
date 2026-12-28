import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/notice_center.dart';
import '../../data/oksign_notifier.dart';
import '../../data/settings.dart';
import '../routes.dart';
import '../widgets/common.dart';

/// 通知与提醒：通知中心入口、分类开关、系统通知、横幅与自动检查频率。
class SettingsNoticePage extends StatelessWidget {
  const SettingsNoticePage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<FrostedSettings>();
    final scheme = context.colorScheme;
    final center = context.watch<NoticeCenter>();
    final unread = center.unreadCount;
    return FrostedPage(
      title: '通知与提醒',
      body: ListView(
        padding: EdgeInsets.only(
          top: pageTopInset(context) + 4,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          const FrostedSectionTitle('通知入口'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(SettingsGlyphs.notification, size: 20),
                title: const Text('通知中心'),
                subtitle: Text(
                  unread > 0
                      ? '$unread 条未读 · 回复 ${center.unreadOf(NoticeKind.reply)}'
                            ' · 点赞 ${center.unreadOf(NoticeKind.like)}'
                            ' · @提到 ${center.unreadOf(NoticeKind.at)}'
                      : '回复、点赞与 @提到 都集中在这里查看',
                ),
                trailing: unread > 0
                    ? FrostedTag(label: '$unread', color: scheme.error)
                    : const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () => openNoticeCenter(context),
              ),
            ],
          ),
          const FrostedSectionTitle('提醒类型'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.comment, size: 20),
                title: const Text('回复通知'),
                subtitle: const Text('有人回复你的帖子时提醒'),
                trailing: Switch(
                  value: settings.notifyReplies,
                  onChanged: settings.setNotifyReplies,
                ),
                onPressed: () =>
                    settings.setNotifyReplies(!settings.notifyReplies),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.heart, size: 20),
                title: const Text('点赞通知'),
                subtitle: const Text('有人赞你的帖子或楼层时提醒'),
                trailing: Switch(
                  value: settings.notifyLikes,
                  onChanged: settings.setNotifyLikes,
                ),
                onPressed: () => settings.setNotifyLikes(!settings.notifyLikes),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.at, size: 20),
                title: const Text('@提到通知'),
                subtitle: const Text('有人在帖子里 @你时提醒'),
                trailing: Switch(
                  value: settings.notifyAt,
                  onChanged: settings.setNotifyAt,
                ),
                onPressed: () => settings.setNotifyAt(!settings.notifyAt),
              ),
            ],
          ),
          const FrostedSectionTitle('提醒方式'),
          FrostedSettingsGroup(
            children: [
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.bell, size: 20),
                title: const Text('系统通知栏提醒'),
                subtitle: const Text('新回复、点赞或 @提到推送到系统通知栏，后台定时生效，点开直达原帖'),
                trailing: Switch(
                  value: settings.notifySystem,
                  onChanged: (v) async {
                    await settings.setNotifySystem(v);
                    if (v) await noticeNotifier.requestPermission();
                  },
                ),
                onPressed: () async {
                  final next = !settings.notifySystem;
                  await settings.setNotifySystem(next);
                  if (next) await noticeNotifier.requestPermission();
                },
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.info, size: 20),
                title: const Text('新通知横幅'),
                subtitle: const Text('应用在前台时从顶上弹一条，点开进通知中心'),
                trailing: Switch(
                  value: settings.notifyBanner,
                  onChanged: settings.setNotifyBanner,
                ),
                onPressed: () =>
                    settings.setNotifyBanner(!settings.notifyBanner),
              ),
              FrostedListRow(
                leading: const GlyphIcon(ActionGlyphs.clock, size: 20),
                title: const Text('自动检查'),
                subtitle: Text(
                  settings.notifySystem &&
                          settings.notifyInterval.minutes > 0 &&
                          settings.notifyInterval.minutes < 15
                      ? '${settings.notifyInterval.label}（后台按系统下限每 15 分钟）'
                      : settings.notifyInterval.label,
                ),
                trailing: const GlyphIcon(Glyphs.chevronForward, size: 16),
                onPressed: () => _pickNotifyInterval(context, settings),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _pickNotifyInterval(
  BuildContext context,
  FrostedSettings settings,
) async {
  final picked = await showFrostedChoices<NotifyInterval>(
    context,
    title: '自动检查通知',
    choices: [
      for (final interval in NotifyInterval.values)
        FrostedChoice(
          value: interval,
          label: interval.label,
          selected: interval == settings.notifyInterval,
        ),
    ],
  );
  if (picked == null) return;
  await settings.setNotifyInterval(picked);
}
