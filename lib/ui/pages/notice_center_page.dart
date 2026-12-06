import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/notice_center.dart';
import '../../data/store.dart';
import '../routes.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';
import '../widgets/notice_card.dart';
import '../widgets/refresh.dart';
import '../widgets/segmented_capsule.dart';

/// 通知中心：回复 / 点赞 / @提到 合成一条时间线，未读按账号记在本地。
///
/// 消息页按类型分栏浏览，这里给的是「最近发生了什么」的一屏：胶囊筛类型，
/// 点一条进对应帖子并记为已读，右上角「全部已读」一次清掉角标。
class NoticeCenterPage extends StatefulWidget {
  const NoticeCenterPage({super.key});

  @override
  State<NoticeCenterPage> createState() => _NoticeCenterPageState();
}

enum _Filter { all, reply, like, at }

class _NoticeCenterPageState extends State<NoticeCenterPage> {
  _Filter _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    // 打开就回源一次，但不再弹横幅（用户已经在看通知了）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(context.read<NoticeCenter>().refresh(announce: false));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final center = context.watch<NoticeCenter>();
    final items = switch (_filter) {
      _Filter.all => center.items,
      _Filter.reply => [
        for (final item in center.items)
          if (item.kind == NoticeKind.reply) item,
      ],
      _Filter.like => [
        for (final item in center.items)
          if (item.kind == NoticeKind.like) item,
      ],
      _Filter.at => [
        for (final item in center.items)
          if (item.kind == NoticeKind.at) item,
      ],
    };
    return FrostedPage(
      title: '通知中心',
      actions: [
        IconButton(
          onPressed: () => unawaited(center.refresh(announce: false)),
          tooltip: '刷新',
          icon: const GlyphIcon(FrostedGlyphs.refresh, size: 22),
        ),
        if (center.unreadCount > 0)
          TextButton(onPressed: center.markAllSeen, child: const Text('全部已读')),
      ],
      body: Column(
        children: [
          SizedBox(height: pageTopInset(context)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: FrostedSegmentedControl<_Filter>(
              value: _filter,
              onChanged: (value) => setState(() => _filter = value),
              segments: const [
                (_Filter.all, '全部'),
                (_Filter.reply, '回复'),
                (_Filter.like, '点赞'),
                (_Filter.at, '@提到'),
              ],
            ),
          ),
          Expanded(child: _body(context, center, items)),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    NoticeCenter center,
    List<NoticeItem> items,
  ) {
    if (items.isEmpty) {
      if (center.loading) return const FrostedLoading(label: '正在读通知…');
      final error = center.error;
      final loggedIn = context.select<FrostedStore, bool>(
        (store) => store.isLoggedIn,
      );
      return FrostedRefresh(
        onRefresh: () => center.refresh(announce: false),
        topInset: 8,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: ClampingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 32).clamp(
                  0.0,
                  double.infinity,
                ),
              ),
              child: FrostedEmpty(
                title: error != null
                    ? '加载通知失败'
                    : (loggedIn ? _emptyTitle : '登录后才有通知'),
                message: error != null
                    ? cleanError(error)
                    : '有人回复、点赞你的帖子或 @你时，会集中出现在这里',
                icon: FrostedGlyphs.bell,
                action: loggedIn
                    ? null
                    : FilledButton(
                        onPressed: () => openLogin(context),
                        child: const Text('去登录'),
                      ),
              ),
            ),
          ),
        ),
      );
    }
    return FrostedRefresh(
      onRefresh: () => center.refresh(announce: false),
      topInset: 8,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(
          14,
          4,
          14,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: items.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index >= items.length) {
            return Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(
                child: Text(
                  _footer(center),
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: context.colorScheme.onSurfaceVariant),
                ),
              ),
            );
          }
          return _tile(context, center, items[index]);
        },
      ),
    );
  }

  String get _emptyTitle => switch (_filter) {
    _Filter.reply => '还没有收到回复',
    _Filter.like => '还没有人赞过你',
    _Filter.at => '还没有人 @你',
    _Filter.all => '还没有通知',
  };

  String _footer(NoticeCenter center) {
    final checkedAt = center.lastCheckedAt;
    if (checkedAt == null) return '下拉刷新';
    return '更新于 ${formatTiebaTime(checkedAt)} · 下拉刷新';
  }

  Widget _tile(BuildContext context, NoticeCenter center, NoticeItem item) {
    return NoticeCard(
      item: item.item,
      action: item.action,
      kind: item.kind,
      unread: center.isUnread(item.id),
      onTap: () {
        center.markSeen(item.id);
        openThread(
          context,
          threadId: item.item.threadId,
          forumName: item.item.forumName,
          postId: item.item.postId > 0 ? item.item.postId : null,
          initialTitle: item.item.title,
        );
      },
    );
  }
}
