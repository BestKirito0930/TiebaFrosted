import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import 'glyphs.dart';

/// 委托 `prism_ui` 统一的 [PullToRefresh]（Prism 药丸 / M3 Expressive 40dp 圆形悬浮指示器）。
class FrostedRefresh extends StatelessWidget {
  const FrostedRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.topInset = 0,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final double topInset;

  @override
  Widget build(BuildContext context) {
    return PullToRefresh(
      onRefresh: onRefresh,
      topInset: topInset,
      pullGlyph: FrostedGlyphs.refresh,
      child: child,
    );
  }
}
