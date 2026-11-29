import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../data/font_scale.dart';
import '../data/settings.dart';

/// 把分类排版设置接到文字上：字号按倍数缩放，行高比例不变；字重按档位覆盖。
extension FrostedFontTuning on BuildContext {
  /// 只在该分类的配置变化时重建调用方，拖动别的分类不会牵动整页。
  FontTuning fontTuningOf(FontCategory category) =>
      select<FrostedSettings, FontTuning>(
        (settings) => settings.tuningOf(category),
      );

  TextStyle tuneText(
    AppTextStyle base,
    FontCategory category, {
    bool emphasized = false,
  }) {
    final style = base.of(this, emphasized: emphasized);
    final tuning = fontTuningOf(category);
    if (tuning.isNeutral) return style;
    return style.copyWith(
      fontSize: style.fontSize == null ? null : style.fontSize! * tuning.scale,
      fontWeight: tuning.weight.weight ?? style.fontWeight,
    );
  }
}
