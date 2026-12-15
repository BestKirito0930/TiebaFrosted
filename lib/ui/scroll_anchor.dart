import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 列表续看位置：内容区（顶栏下面那条线）里的第一条可见项，以及它的开头
/// 已经卷到内容区上方多少像素。
///
/// `ListView` 没有 `scrollToItem`，所以冷启动恢复位置时先按平均卡片高度估一个
/// 偏移，再按实际渲染出来的子项修正几轮，卡片高矮差得再多也能落到那一张上。
///
/// 判据用子项的 `layoutOffset`（SliverList 内坐标，不含 `ListView.padding`），
/// 不把顶栏高度算进去：列表顶部的留白是给浮动顶栏让位的，落在那一块里的上一张
/// 卡片尾巴不算「可见」，否则每次续看都会多记前一张，恢复后再存就越跑越偏。
///
/// 注意返回的是 **sliver 子项下标**，不是数据列表下标：`ListView.separated`
/// 会把分隔条也算一个子项（第 k 条是第 2k 个），调用方要自己换算。
({int index, double offset})? firstVisibleAnchor(ScrollController controller) {
  if (!controller.hasClients || controller.positions.length != 1) return null;
  final sliver = _sliverOf(controller);
  if (sliver == null) return null;
  final pixels = controller.position.pixels;
  for (
    var child = sliver.firstChild;
    child != null;
    child = sliver.childAfter(child)
  ) {
    final data = child.parentData;
    if (data is! SliverMultiBoxAdaptorParentData) continue;
    final index = data.index;
    final layoutOffset = data.layoutOffset;
    if (index == null || layoutOffset == null) continue;
    if (layoutOffset + child.size.height > pixels + 0.5) {
      return (
        index: index,
        offset: (pixels - layoutOffset).clamp(0.0, double.infinity),
      );
    }
  }
  return null;
}

/// 把列表滚到第 [index] 项、项内偏移 [offset]。
///
/// 估算步长用当前真正布局出来的子项平均高度，而不是常量 320：长图 / 长文
/// 卡片常比 320 高得多，固定步长一路顶在 maxScrollExtent 上会永远够不到
/// 深处的目标；按实际高度逼近，最多 24 轮也能落准。
Future<void> restoreScrollTo(
  ScrollController controller,
  int index,
  double offset, {
  double estimatedItemHeight = 320,
}) async {
  if (!controller.hasClients) {
    // 列表可能还没挂上（首帧还在加载态），等一帧再试一次。
    await WidgetsBinding.instance.endOfFrame;
    if (!controller.hasClients) return;
  }
  if (controller.positions.length != 1) return;
  final position = controller.position;
  double clamp(double value) => value.clamp(0.0, position.maxScrollExtent);

  controller.jumpTo(clamp(index * estimatedItemHeight + offset));
  for (var pass = 0; pass < 24; pass++) {
    await WidgetsBinding.instance.endOfFrame;
    if (!controller.hasClients) return;
    final sliver = _sliverOf(controller);
    if (sliver == null) return;
    final range = _visibleRange(sliver);
    if (range == null) return;
    final (first, last) = range;
    double target;
    if (index < first) {
      final step =
          (first - index) * (_averageExtent(sliver) ?? estimatedItemHeight);
      target = clamp(controller.offset - step);
    } else if (index > last) {
      final step =
          (index - last) * (_averageExtent(sliver) ?? estimatedItemHeight);
      target = clamp(controller.offset + step);
    } else {
      final layoutOffset = _layoutOffsetOf(sliver, index);
      if (layoutOffset == null) return;
      target = clamp(layoutOffset + offset);
    }
    if ((target - controller.offset).abs() < 0.5) return;
    controller.jumpTo(target);
  }
}

double? _averageExtent(RenderSliverMultiBoxAdaptor sliver) {
  var total = 0.0;
  var count = 0;
  for (
    var child = sliver.firstChild;
    child != null;
    child = sliver.childAfter(child)
  ) {
    total += child.size.height;
    count++;
  }
  if (count == 0) return null;
  final average = total / count;
  return average > 1 ? average : null;
}

RenderSliverMultiBoxAdaptor? _sliverOf(ScrollController controller) {
  final root = controller.position.context.storageContext.findRenderObject();
  if (root == null) return null;
  RenderSliverMultiBoxAdaptor? found;
  void visit(RenderObject node) {
    if (found != null) return;
    if (node is RenderSliverMultiBoxAdaptor) {
      found = node;
      return;
    }
    node.visitChildren(visit);
  }

  visit(root);
  return found;
}

(int, int)? _visibleRange(RenderSliverMultiBoxAdaptor sliver) {
  int? first;
  int? last;
  for (
    var child = sliver.firstChild;
    child != null;
    child = sliver.childAfter(child)
  ) {
    final data = child.parentData;
    if (data is! SliverMultiBoxAdaptorParentData) continue;
    final index = data.index;
    if (index == null) continue;
    first ??= index;
    last = index;
  }
  if (first == null || last == null) return null;
  return (first, last);
}

double? _layoutOffsetOf(RenderSliverMultiBoxAdaptor sliver, int index) {
  for (
    var child = sliver.firstChild;
    child != null;
    child = sliver.childAfter(child)
  ) {
    final data = child.parentData;
    if (data is! SliverMultiBoxAdaptorParentData) continue;
    if (data.index == index) return data.layoutOffset;
  }
  return null;
}
