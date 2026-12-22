import 'package:flutter/widgets.dart';

/// MD Glass 2.0 双设计语言体系的视觉风格枚举。
///
/// 枚举整型值持久化进宿主设置键 `ui_style`，严禁调整已有成员顺序：
/// `0` = Prism 液态玻璃（默认），`1` = Material 3 Expressive。
enum UiStyle {
  prism,
  material3;

  static UiStyle fromIndex(int? index) =>
      index == 1 ? UiStyle.material3 : UiStyle.prism;
}

/// 全局共享的无障碍对比度档位（透传至 HCT DynamicColor 计算）。
enum M3ContrastLevel {
  standard(0.0, '标准'),
  medium(0.5, '中等'),
  high(1.0, '高对比');

  const M3ContrastLevel(this.value, this.label);

  final double value;
  final String label;

  static M3ContrastLevel fromIndex(int? index) => switch (index) {
    1 => M3ContrastLevel.medium,
    2 => M3ContrastLevel.high,
    _ => M3ContrastLevel.standard,
  };
}

/// 将 MD Glass 2.0 的当前风格、对比度档位与 AMOLED 纯黑状态向下传播至整棵子树。
///
/// 缺省未挂载时默认回退到 [UiStyle.prism]，保证既有单测与旧宿主行为零改变。
class UiStyleScope extends InheritedWidget {
  const UiStyleScope({
    super.key,
    required this.style,
    this.contrastLevel = M3ContrastLevel.standard,
    this.pureBlack = false,
    required super.child,
  });

  final UiStyle style;
  final M3ContrastLevel contrastLevel;
  final bool pureBlack;

  static UiStyleScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UiStyleScope>();

  static UiStyle of(BuildContext context) =>
      maybeOf(context)?.style ?? UiStyle.prism;

  static M3ContrastLevel contrastOf(BuildContext context) =>
      maybeOf(context)?.contrastLevel ?? M3ContrastLevel.standard;

  static bool pureBlackOf(BuildContext context) =>
      maybeOf(context)?.pureBlack ?? false;

  @override
  bool updateShouldNotify(UiStyleScope oldWidget) =>
      style != oldWidget.style ||
      contrastLevel != oldWidget.contrastLevel ||
      pureBlack != oldWidget.pureBlack;
}

extension UiStyleContext on BuildContext {
  UiStyle get uiStyle => UiStyleScope.of(this);

  bool get isM3 => uiStyle == UiStyle.material3;

  M3ContrastLevel get contrastLevel => UiStyleScope.contrastOf(this);

  bool get isPureBlack => UiStyleScope.pureBlackOf(this);
}
