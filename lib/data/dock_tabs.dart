import 'package:flutter/foundation.dart';

/// 底栏四格的稳定身份：顺序可自定义，所以持久化存名字而不是下标。
enum DockTab {
  home('首页'),
  feed('动态'),
  notifications('消息'),
  me('我的');

  const DockTab(this.label);

  final String label;

  /// 版本升级新增格子时旧数据里可能没有，因此解析失败返回 null。
  static DockTab? byName(String? name) {
    for (final tab in values) {
      if (tab.name == name) return tab;
    }
    return null;
  }
}

/// 出厂顺序，也是「重置」的目标。
const List<DockTab> defaultDockTabOrder = [
  DockTab.home,
  DockTab.feed,
  DockTab.notifications,
  DockTab.me,
];

/// 去重、丢弃未知项、补齐缺失项，长度恒等于 [DockTab.values] 的长度。
List<DockTab> normalizeDockTabOrder(Iterable<DockTab> order) {
  final seen = <DockTab>{};
  final result = <DockTab>[];
  for (final tab in order) {
    if (seen.add(tab)) result.add(tab);
  }
  for (final tab in defaultDockTabOrder) {
    if (seen.add(tab)) result.add(tab);
  }
  return result;
}

/// [SliverReorderableList.onReorderItem] 的语义：[newIndex] 已经是移除后落位的下标，
/// 不需要再为「插入前移除」做 -1 修正（那是旧 onReorder 的约定）。
List<DockTab> moveDockTab(List<DockTab> order, int oldIndex, int newIndex) {
  final next = List<DockTab>.of(order);
  if (oldIndex < 0 || oldIndex >= next.length) return next;
  final target = newIndex.clamp(0, next.length - 1);
  if (target == oldIndex) return next;
  next.insert(target, next.removeAt(oldIndex));
  return next;
}

bool isDefaultDockTabOrder(List<DockTab> order) =>
    listEquals(order, defaultDockTabOrder);
