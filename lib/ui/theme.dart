import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../data/settings.dart';

/// 贴吧蓝作为默认强调色种子（支持 Android 12+ Monet 覆盖）。
const defaultAccent = Color(0xFF4E9EF5);

/// 应用启动时采到的系统 Monet 壁纸种子色，供外观设置页展示真实预览色点。
Color? systemMonetLightSeed;
Color? systemMonetDarkSeed;

Color? systemMonetSeed({required bool dark}) =>
    dark ? systemMonetDarkSeed : systemMonetLightSeed;

/// 色相循环的周期与步长：36 秒走完一整圈，每 600ms 走 6°。
///
/// 周期是步长的整数倍，一格正好是一圈里的等分点——量化到格之后，同一拍里
/// 无论 build 多少次拿到的都是同一档颜色，不会「重新算一次时间」就换掉主题
/// 身份（[ThemeData] 没有 ==，身份一变就等于全树重建 + 一次主题过渡）。
const hueCyclePeriodMs = 36000;
const hueCycleStepMs = 600;
const hueCycleSteps = hueCyclePeriodMs ~/ hueCycleStepMs;

/// 色相循环现在走到第几格（`0 .. hueCycleSteps - 1`）。
int hueCycleStepAt(DateTime now) =>
    (now.millisecondsSinceEpoch % hueCyclePeriodMs) ~/ hueCycleStepMs;

/// 色相循环第 [step] 格的强调色。
int hueCycleArgb(int step, {required bool dark}) {
  final hue = (step % hueCycleSteps) / hueCycleSteps * 360;
  return argbFromHsv(hue, dark ? 0.78 : 0.82, dark ? 0.94 : 0.88);
}

int accentArgbAt(int configured, {required bool dark, DateTime? now}) {
  if (configured == accentHueCycle) {
    return hueCycleArgb(hueCycleStepAt(now ?? DateTime.now()), dark: dark);
  }
  if (configured == 0) {
    return (systemMonetSeed(dark: dark) ?? defaultAccent).toARGB32();
  }
  return configured | 0xFF000000;
}

/// HSV → 0xAARRGGBB；[hue] 接受任意实数，会规整到一圈之内。
///
/// 调色盘滑杆与色相循环共用这一份实现：两条路径取出来的颜色必须是同一个算法，
/// 否则「色相循环停在某个角度」和「手动调到同一个角度」会跳出两个色。
int argbFromHsv(double hue, double saturation, double value) {
  final s = saturation.clamp(0.0, 1.0);
  final v = value.clamp(0.0, 1.0);
  final h = ((hue % 360) + 360) % 360;
  final c = v * s;
  final x = c * (1 - ((h / 60) % 2 - 1).abs());
  final m = v - c;
  final (double r, double g, double b) = switch (h ~/ 60) {
    0 => (c, x, 0),
    1 => (x, c, 0),
    2 => (0, c, x),
    3 => (0, x, c),
    4 => (x, 0, c),
    _ => (c, 0, x),
  };
  int channel(double portion) => ((portion + m) * 255).round().clamp(0, 255);
  return (0xFF << 24) | (channel(r) << 16) | (channel(g) << 8) | channel(b);
}

/// 0xAARRGGBB → HSV。调色盘拿它把当前强调色回填到三根滑杆上。
({double hue, double saturation, double value}) hsvFromArgb(int argb) {
  final r = ((argb >> 16) & 0xFF) / 255;
  final g = ((argb >> 8) & 0xFF) / 255;
  final b = (argb & 0xFF) / 255;
  final max = [r, g, b].reduce((a, b) => a > b ? a : b);
  final min = [r, g, b].reduce((a, b) => a < b ? a : b);
  final delta = max - min;
  final hue = switch (delta) {
    0 => 0.0,
    _ when max == r => (60 * ((g - b) / delta)) % 360,
    _ when max == g => 60 * ((b - r) / delta) + 120,
    _ => 60 * ((r - g) / delta) + 240,
  };
  return (
    hue: (hue % 360 + 360) % 360,
    saturation: max == 0 ? 0.0 : delta / max,
    value: max,
  );
}

/// `#RRGGBB` 文本；强调色永远不透明，alpha 不进这一份展示（也进不了输入）。
String argbToHex(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0')}';

/// 解析用户输入的十六进制颜色：`RRGGBB` / `#RRGGBB` / `#RGB` / `0xRRGGBB`，
/// 也容忍把 alpha 一起粘进来（`#AARRGGBB`，只取后六位）。
///
/// 非法输入返回 null，由调用方决定提示方式。
int? parseArgbHex(String text) {
  var raw = text.trim().toUpperCase();
  if (raw.startsWith('#')) raw = raw.substring(1);
  if (raw.startsWith('0X')) raw = raw.substring(2);
  if (!RegExp(r'^[0-9A-F]+$').hasMatch(raw)) return null;
  raw = switch (raw.length) {
    3 => '${raw[0]}${raw[0]}${raw[1]}${raw[1]}${raw[2]}${raw[2]}',
    6 => raw,
    8 => raw.substring(2),
    _ => '',
  };
  if (raw.isEmpty) return null;
  return int.parse(raw, radix: 16) | 0xFF000000;
}

ThemeData frostedTheme({
  required Brightness brightness,
  required int accentArgb,
  ColorStyle style = ColorStyle.soft,
  UiStyle uiStyle = UiStyle.prism,
  double contrastLevel = 0.0,
  bool pureBlack = false,
  Color? exactAccent,
  bool backdrop = false,
}) {
  final isM3 = uiStyle == UiStyle.material3;
  var scheme = seededColorScheme(
    seedColor: Color(accentArgb),
    brightness: brightness,
    style: style,
    uiStyle: uiStyle,
    contrastLevel: contrastLevel,
    pureBlack: pureBlack,
  );
  // M3 下不再用 exactAccent 强覆盖 primary，避免破坏 primaryContainer / onPrimary 对比度。
  if (!isM3 && exactAccent != null && style != ColorStyle.monochrome) {
    scheme = scheme.copyWith(
      primary: exactAccent,
      onPrimary: exactAccent.computeLuminance() > 0.55
          ? const Color(0xE6000000)
          : const Color(0xFFFFFFFF),
      surfaceTint: exactAccent,
    );
  }
  if (backdrop) {
    scheme = _withBackdropSurfaces(scheme, isM3: isM3);
  }
  return ThemeData(
    colorScheme: scheme,
    uiStyle: uiStyle,
    scaffoldBackgroundColor: SurfaceLevel.page.colorOf(scheme, m3: isM3),
    fontFamilyFallback: const [
      'PingFang SC',
      'Noto Sans CJK SC',
      'Source Han Sans SC',
      'Microsoft YaHei',
      'sans-serif',
    ],
  );
}

/// 自定义背景图模式下的半透明表面：
/// - Prism：页 < 卡片 < 浮层依次更实，保证底图可见且文字清晰；
/// - M3 Expressive：纯半透明 5 阶 Tonal 色阶（72%–92%），不叠加组件级模糊。
ColorScheme _withBackdropSurfaces(ColorScheme scheme, {bool isM3 = false}) {
  Color a(Color color, double alpha) =>
      color.withValues(alpha: (color.a * alpha).clamp(0.0, 1.0));
  if (isM3) {
    return scheme.copyWith(
      surface: a(scheme.surface, 0.72),
      surfaceDim: a(scheme.surfaceDim, 0.70),
      surfaceBright: a(scheme.surfaceBright, 0.88),
      surfaceContainerLowest: a(scheme.surfaceContainerLowest, 0.66),
      surfaceContainerLow: a(scheme.surfaceContainerLow, 0.74),
      surfaceContainer: a(scheme.surfaceContainer, 0.80),
      surfaceContainerHigh: a(scheme.surfaceContainerHigh, 0.88),
      surfaceContainerHighest: a(scheme.surfaceContainerHighest, 0.92),
    );
  }
  return scheme.copyWith(
    surface: a(scheme.surface, 0.70),
    surfaceDim: a(scheme.surfaceDim, 0.68),
    surfaceBright: a(scheme.surfaceBright, 0.86),
    surfaceContainerLowest: a(scheme.surfaceContainerLowest, 0.62),
    surfaceContainerLow: a(scheme.surfaceContainerLow, 0.66),
    surfaceContainer: a(scheme.surfaceContainer, 0.72),
    surfaceContainerHigh: a(scheme.surfaceContainerHigh, 0.82),
    surfaceContainerHighest: a(scheme.surfaceContainerHighest, 0.88),
  );
}

extension FrostedColors on BuildContext {
  ColorScheme get scheme => Theme.of(this).colorScheme;
  Color get ink => scheme.onSurface;
  Color get inkSecondary => scheme.onSurfaceVariant;
  Color get inkTertiary => scheme.onSurfaceVariant.withValues(alpha: 0.7);
  Color get accent => scheme.primary;
  Color get danger => scheme.error;
  Color get success => const Color(0xFF30D158);
  Color get warning => const Color(0xFFFF9F0A);
  Color get cardFill => surfaceLevel.next.colorOf(scheme);
  Color get pageFill => SurfaceLevel.page.colorOf(scheme);
  bool get isDark => scheme.brightness == Brightness.dark;
}

/// 楼中楼背景的 Monet 取色：在当前表面层级的底色上叠一层由主题种子色生成的
/// 灰调容器（[ColorScheme.secondaryContainer]）。
///
/// 主色容器（primaryContainer）彩度太高，铺成大块背景会很抢眼；这里改用同一种子
/// 色里彩度更低的 secondaryContainer，并压低叠加比例，只留一点壁纸色调。浅色主题
/// 用淡色调、深色主题保持暗调；壁纸 Monet、自定义强调色与色相循环都会通过当前
/// [ColorScheme] 自动反映到这里。卡片样式与融合样式的楼中楼预览块、楼中楼卡片
/// 共用同一份算法。
Color monetSubPostSurface(
  ColorScheme scheme,
  SurfaceLevel level, {
  bool isM3 = false,
}) {
  final base = isM3 ? scheme.surfaceContainerHigh : level.colorOf(scheme);
  final dark = scheme.brightness == Brightness.dark;
  return Color.alphaBlend(
    scheme.secondaryContainer.withValues(
      alpha: isM3 ? (dark ? 0.24 : 0.28) : (dark ? 0.36 : 0.42),
    ),
    base,
  );
}

String formatCount(int value) {
  if (value < 0) return '0';
  if (value < 10000) return '$value';
  if (value < 100000000) {
    final wan = value / 10000;
    return '${_trim(wan)}万';
  }
  final yi = value / 100000000;
  return '${_trim(yi)}亿';
}

String _trim(double value) {
  final text = value >= 100
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

String joinMeta(List<String> parts) =>
    parts.where((part) => part.trim().isNotEmpty).join(' · ');

/// 一层楼的元信息：用户名 · 楼层 · 时间 · IP属地。
///
/// 评论区的两种排版（卡片 / 融合）都走这一份：同一层楼在两种样式之间来回切，
/// 这行字的顺序、内容与时间格式不该跟着变。融合样式曾经自己拼「@ID · 只到天」，
/// 结果和卡片并排看像两套东西。
String floorMetaLine({
  String userName = '',
  int floor = 0,
  int time = 0,
  String ipAddress = '',
}) => joinMeta([
  userName,
  if (floor > 0) '$floor楼',
  if (time > 0) formatTiebaTime(time),
  ipAddress,
]);

/// 楼层元信息的字号：卡片与融合共用，别再各自挑 caption1 / footnote。
TextStyle floorMetaStyle(BuildContext context) => AppTextStyle.footnote
    .of(context)
    .copyWith(color: context.colorScheme.onSurfaceVariant);

String formatTiebaTime(int timestampSec, {DateTime? now}) {
  if (timestampSec <= 0) return '';
  final ms = timestampSec > 100000000000 ? timestampSec : timestampSec * 1000;
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  final current = now ?? DateTime.now();
  final diff = current.difference(dt);
  if (diff.inSeconds < 60 && diff.inSeconds >= 0) return '刚刚';
  if (diff.inMinutes < 60 && diff.inMinutes >= 0) return '${diff.inMinutes}分钟前';
  // 只看「过去多久」，不看是不是同一个自然日：凌晨 1 点看昨晚 23 点的帖子
  // 才两小时，按自然日比较会突然变成日期串，反而比实际更像个旧帖。
  if (diff.inHours < 24 && diff.inHours >= 0) {
    return '${diff.inHours}小时前';
  }
  String two(int n) => n < 10 ? '0$n' : '$n';
  if (dt.year == current.year) {
    return '${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }
  return '${dt.year}-${two(dt.month)}-${two(dt.day)}';
}

/// 融合样式评论区用的紧凑时间：与发帖地排在同一行，只留到天。
///
/// 今天给「HH:mm」，今年给「MM-DD」，跨年补年份；一小时内的相对时间与
/// [formatTiebaTime] 保持一致。
String formatTiebaDay(int timestampSec, {DateTime? now}) {
  if (timestampSec <= 0) return '';
  final ms = timestampSec > 100000000000 ? timestampSec : timestampSec * 1000;
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  final current = now ?? DateTime.now();
  final diff = current.difference(dt);
  if (diff.inSeconds < 60 && diff.inSeconds >= 0) return '刚刚';
  if (diff.inMinutes < 60 && diff.inMinutes >= 0) return '${diff.inMinutes}分钟前';
  String two(int n) => n < 10 ? '0$n' : '$n';
  if (dt.year == current.year) {
    if (dt.month == current.month && dt.day == current.day) {
      return '${two(dt.hour)}:${two(dt.minute)}';
    }
    return '${two(dt.month)}-${two(dt.day)}';
  }
  return '${dt.year}-${two(dt.month)}-${two(dt.day)}';
}
