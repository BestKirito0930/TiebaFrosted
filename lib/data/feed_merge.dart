import 'models.dart';

/// 刷新动态流时把新抓到的帖子并到已有列表前面，旧帖原样保留下方。
///
/// 返回的 `markerId` 是刷新后「上次刷到这里」分隔线要贴的那条帖子：
/// 只要这次真的抓到了旧列表里没有的新帖，就钉在刷新前的第一条上——
/// 新帖全部在它上面，用户看完新帖往下滑正好看到那条线；没有新帖时为 null。
///
/// 去重按 [TiebaThread.effectiveId]：抓回来的列表里可能夹着已经看过的旧帖，
/// 本次抓取内部也可能重复。旧列表的顺序和对象保持不动。
({List<TiebaThread> threads, String? markerId}) mergeRefreshedFeed({
  required List<TiebaThread> previous,
  required List<TiebaThread> fetched,
}) {
  final previousIds = {for (final t in previous) t.effectiveId};
  final freshIds = <int>{};
  final fresh = <TiebaThread>[];
  for (final t in fetched) {
    final id = t.effectiveId;
    if (previousIds.contains(id) || !freshIds.add(id)) continue;
    fresh.add(t);
  }
  if (fresh.isEmpty) return (threads: previous, markerId: null);
  return (
    threads: [...fresh, ...previous],
    markerId: previous.isEmpty ? null : previous.first.effectiveId.toString(),
  );
}
