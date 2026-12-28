import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dock_tabs.dart';
import 'font_scale.dart';
import 'models.dart' show ForumSortMode;

/// 特殊强调色值：跟随色相缓慢循环。
const int accentHueCycle = -1;

/// 自定义调色盘最多收几个颜色：满了之后新收的挤掉最早的那个。
const int maxAccentPaletteColors = 12;

/// 「求 Star」页从第几次冷启动起进入候场：第二次进入。
///
/// 只在「第一次进入」之后才谈打扰：新装用户第一次进来还在看欢迎页，
/// 第二次已经看过一遍界面，这时候问一句「要不要点个 Star」才不算唐突。
const int v2StarAskLaunch = 2;

/// 把调色盘整理成「不透明、去重、保序」的一串 ARGB。
///
/// 盘子里存的是候选强调色，[accentHueCycle]（-1）和 [accentColor] 的 Monet
/// 哨兵值（0）都不是颜色，一律丢掉；alpha 一律补成 FF，强调色本身不透明。
List<int> normalizeAccentPalette(Iterable<int> colors) {
  final seen = <int>{};
  final out = <int>[];
  for (final color in colors) {
    if (color <= 0) continue;
    final argb = color | 0xFF000000;
    if (!seen.add(argb)) continue;
    out.add(argb);
    if (out.length >= maxAccentPaletteColors) break;
  }
  return out;
}

/// 液态玻璃档位（关 / 标准 / 超高）。
enum LiquidGlassLevel { off, standard, ultra }

/// 信息流卡片预览图尺寸档位（#42）。
enum FeedImageSize {
  compact('紧凑'),
  standard('标准'),
  large('大图');

  const FeedImageSize(this.label);

  final String label;

  static FeedImageSize fromIndex(int? index) {
    if (index == null || index < 0 || index >= values.length) return standard;
    return values[index];
  }
}

/// 评论区「楼层间距与留白」的松紧范围：1.0 是默认那套间距。
const double minCommentSpacing = 0.7;
const double maxCommentSpacing = 1.6;

/// 自定义全局背景图的模糊度范围（高斯 sigma 整数档）。
const int minBackgroundBlur = 0;
const int maxBackgroundBlur = 30;
const int defaultBackgroundBlur = 12;

int normalizeBackgroundBlur(int value) =>
    value.clamp(minBackgroundBlur, maxBackgroundBlur);

/// 帖子详情页评论区的楼层排版：卡片（每层一张卡）或融合（铺在页面上）。
enum CommentStyle { card, merged }

/// 平板模式：跟随屏幕 / 总是平板 / 总是手机。
///
/// 「平板」形态是左侧栏 +（宽度 ≥ 720dp 时）双栏 + 有上限的内容列；「手机」形态
/// 是底部悬浮栏 + 单栏铺满。只有 [auto] 会随窗口尺寸/旋转自动切换——把用户按在
/// 一个固定形态上以后，转头、折起、拉窗口都不再改形态，直到改回跟随屏幕。
///
/// 钉住的只是形态：弹窗/顶栏仍按平台口径走（触屏设备一律是手机口径的弹窗），
/// 所以「手机上强制平板」不会把弹窗变成桌面那一套。
enum TabletLayout {
  auto('跟随屏幕'),
  tablet('总是平板'),
  phone('总是手机');

  const TabletLayout(this.label);

  /// 设置页里给用户看的名字。
  final String label;
}

/// 底栏外观：悬浮药丸，或者贴底通栏。
///
/// 「悬浮式」是 iOS 风格的一片胶囊，左右和底部都留白，滚动内容能从它下面
/// 透出来；「固定式」是一条通栏，左右贴边、底边贴住屏幕（手势条的安全区
/// 留在栏内），选中格戴一层淡淡的强调色。两者共用同一组格子、顺序与图标，
/// 只换外壳，切回任意一边都不会影响当前停在哪一页。
enum DockLayout {
  floating('悬浮式'),
  fixed('固定式');

  const DockLayout(this.label);

  /// 设置页里给用户看的名字。
  final String label;
}

/// 通知中心的自动检查频率（[minutes] 为 0 表示只在打开时拉取）。
enum NotifyInterval {
  off(0, '关闭（只在下拉时拉取）'),
  five(5, '每 5 分钟'),
  fifteen(15, '每 15 分钟'),
  thirty(30, '每 30 分钟'),
  hourly(60, '每小时');

  const NotifyInterval(this.minutes, this.label);

  final int minutes;
  final String label;

  static NotifyInterval fromMinutes(int? minutes) {
    for (final value in values) {
      if (value.minutes == minutes) return value;
    }
    return fifteen;
  }
}

/// 推荐页离开后再次打开时的自动刷新阈值。
///
/// [minutes] 为 `0` 表示关闭（仅手动刷新），`-1` 表示每次冷启动或切回前台都刷新。
enum FeedAutoRefresh {
  off(0, '关闭（仅手动刷新）'),
  fifteenMinutes(15, '超过 15 分钟'),
  thirtyMinutes(30, '超过 30 分钟'),
  oneHour(60, '超过 1 小时'),
  threeHours(180, '超过 3 小时'),
  sixHours(360, '超过 6 小时'),
  always(-1, '每次打开都刷新');

  const FeedAutoRefresh(this.minutes, this.label);

  final int minutes;
  final String label;

  static FeedAutoRefresh fromMinutes(int? minutes) {
    for (final value in values) {
      if (value.minutes == minutes) return value;
    }
    return off;
  }

  /// 判断上次刷新时间 [lastUpdatedMs]（毫秒，0 表示未知/旧快照）相对 [nowMs] 是否应自动刷新。
  bool isStale({required int lastUpdatedMs, required int nowMs}) {
    if (this == off) return false;
    if (this == always) return true;
    if (lastUpdatedMs <= 0) return true;
    return nowMs - lastUpdatedMs >= minutes * 60 * 1000;
  }
}

/// 清透液态玻璃底栏默认参数（0% 磨砂 + 100% 折射）。
const double defaultDockFrostAmount = 0.0;
const double defaultDockRefractionAmount = 1.0;

/// 将底栏磨砂/折射比例规范到 `[0.0, 1.0]` 并消除浮点尾差。
double normalizeDockGlassAmount(double value) {
  if (!value.isFinite) return 0.0;
  final clamped = value.clamp(0.0, 1.0).toDouble();
  return (clamped * 100).round() / 100;
}

String dockGlassStyleLabel(DockGlassPreset style) => switch (style) {
  DockGlassPreset.prism => 'Prism 磨砂',
  DockGlassPreset.crystal => '清透液态玻璃',
};

String dockGlassSummary({
  required bool glassEnabled,
  required DockGlassPreset style,
  required double frost,
  required double refraction,
}) {
  if (!glassEnabled) return '已关闭（需先开启液态玻璃）';
  if (style == DockGlassPreset.prism) return 'Prism 磨砂';
  final frostPct = (normalizeDockGlassAmount(frost) * 100).round();
  final refractPct = (normalizeDockGlassAmount(refraction) * 100).round();
  return '清透液态 · 磨砂 $frostPct% · 折射 $refractPct%';
}

/// TiebaFrosted 全部设置项（SharedPreferences + ChangeNotifier）。
class FrostedSettings extends ChangeNotifier {
  FrostedSettings(this._prefs) {
    _load();
  }

  final SharedPreferences _prefs;

  // 外观（MD Glass 2.0 分层存储）
  /// 全局界面设计语言：Prism 液态玻璃（默认）或 Material 3 Expressive。
  UiStyle uiStyle = UiStyle.prism;

  /// 深色模式下启用 AMOLED 纯黑背景（Prism 与 M3 全局共享）。
  bool pureBlack = false;

  /// 无障碍对比度档位（标准 / 中等 / 高对比，Prism 与 M3 全局共享）。
  M3ContrastLevel contrastLevel = M3ContrastLevel.standard;

  /// 是否已展示或跳过 MD Glass 2.0 四屏欢迎页与使用指南。
  bool v2WelcomeShown = false;

  /// 2.0「求 Star」页是否已经触发过。
  ///
  /// 记的是「**显示过**」这一次：页面一挂载就置位并落盘，之后任何一次冷启动
  /// 都不再弹，也没有任何设置项能把它翻回 false。
  bool v2StarAsked = false;

  /// 冷启动计数（含本次启动），由 [registerLaunch] 在进程入口累加。
  int launchCount = 0;

  /// 本次冷启动是否轮到「求 Star」页——[registerLaunch] 算出来的结论，进程内只读。
  bool starAskDue = false;

  /// Material 3 Expressive 独立配色方案（默认 `expressive`），不污染老键 `color_style`。
  ColorStyle m3ColorStyle = ColorStyle.expressive;

  /// Material 3 色调毛玻璃强度档位（默认 `subtle` 轻雾通透），不污染 Prism 键。
  M3GlassMode m3GlassMode = M3GlassMode.subtle;

  /// Material 3 毛玻璃不透明度基准（0.45 ~ 1.00，默认 0.78）。
  double m3GlassOpacity = M3GlassConfig.defaultOpacity;

  /// Material 3 毛玻璃模糊半径系数（0.0 ~ 1.5，默认 1.0）。
  double m3GlassBlur = M3GlassConfig.defaultBlurScale;

  /// Material 3 底栏形态（默认 76dp 贴底毛玻璃，可选 64dp 悬浮毛玻璃胶囊）。
  M3DockLayout m3DockLayout = M3DockLayout.fixed;

  M3GlassConfig get m3GlassConfig => M3GlassConfig(
    mode: m3GlassMode,
    opacity: m3GlassOpacity,
    blurScale: m3GlassBlur,
  );

  int darkMode = 0; // 0 跟随系统 / 1 浅色 / 2 深色
  int accentColor = 0; // 0 跟随壁纸 Monet / ARGB / -1 色相循环
  ColorStyle colorStyle = ColorStyle.soft; // vivid / tinted / soft / monochrome
  LiquidGlassLevel liquidGlass = LiquidGlassLevel.standard;

  /// 自定义调色盘：用户在「外观 → 自定义调色盘」里收藏过的强调色（不透明 ARGB，
  /// 最新的排最前）。
  ///
  /// 和 [accentColor] 分开存：盘子里的是候选，当前用哪一个仍由 [accentColor] 说
  /// 了算，所以换色不会把收藏洗掉，收藏也不会偷偷改变当前主题。
  List<int> accentPalette = const [];

  /// 自定义全局背景图本地路径（存在 App 私有目录，不随账号同步；空串表示未设置）。
  String backgroundImagePath = '';

  /// 自定义背景图模糊度（0 = 原图清晰，30 = 最模糊）。
  int backgroundBlur = defaultBackgroundBlur;

  /// 是否从自定义背景图提取 Monet 主题主色。
  bool backgroundMonet = false;

  /// 已从当前背景图取出的种子色（ARGB，0 表示尚未取色或已清除）。
  int backgroundSeed = 0;

  /// 本次从当前背景图取色是否失败（仅内存态，换图或关闭开关自动重置）。
  bool backgroundSeedFailed = false;

  /// 全局界面圆角比例：0 = 全直角，1 = 设计默认，最高 1.5。
  ///
  /// 卡片、弹窗、面板、按钮、输入框、标签与固定底栏的上沿都按它缩放；
  /// 头像、开关、进度这类「圆是功能」的部件不跟。
  double cornerScale = 1.0;

  /// 减少界面动效：页面转场、底栏弹簧、刷新、横幅与玻璃过渡改为即时切换。
  ///
  /// 系统的「移除动画」无障碍开关也会置上同一个效果；这里是应用内开关。
  bool reduceMotion = false;

  /// 顶栏玻璃描边：默认关，暗色模式下顶栏下沿不会出现一圈亮边。
  ///
  /// 只作用于顶栏；底栏胶囊的边缘折射仍由液态玻璃样式控制。
  bool topBarGlassEdge = false;
  DockGlassPreset dockGlassStyle = DockGlassPreset.prism;
  double dockFrostAmount = defaultDockFrostAmount;
  double dockRefractionAmount = defaultDockRefractionAmount;

  /// 手机底栏的外观：悬浮药丸（默认）或贴底通栏。
  DockLayout dockLayout = DockLayout.floating;
  bool blurEffects = true;
  double fontScale = 1.0;

  /// 屏幕形态：跟随屏幕（默认）/ 总是平板 / 总是手机。
  TabletLayout tabletLayout = TabletLayout.auto;

  /// 分类排版微调（标题 / 楼主名 / 正文 / 回复 / 楼中楼），与 [fontScale] 相乘生效。
  Map<FontCategory, FontTuning> fontTuning = defaultFontTuning;

  /// 全局阅读行距倍率（0.85～1.50，1.0 为默认），与分类行距微调相乘生效。
  double lineHeightScale = 1.0;

  /// 信息流预览图大小档位（紧凑 / 标准 / 大图）。
  FeedImageSize feedImageSize = FeedImageSize.standard;

  // 浏览与交互习惯
  bool loadOriginImage = false;

  /// 图片上传水印类型：0=无水印 / 1=用户名 / 2=贴吧名。
  int picWatermarkType = 0;

  /// 自定义阅读字体本地路径与显示名称（空串 = 系统默认）。
  String customFontPath = '';
  String customFontName = '';
  bool incognitoMode = false;
  bool dimReadThreads = true;
  bool hideIpAddress = false;
  bool showBothUsernameAndNickname = false;
  bool showThreadAbstract = true;
  bool showSingleLineTitle = false;
  bool hideForumSortTip = false;
  bool confirmBeforeLike = false;
  bool quickSwitchAccount = true;

  /// 发贴 / 回贴前提示第三方客户端风险，并可一键改用官方客户端（默认开）。
  bool postOrReplyWarning = true;

  /// 发私信前提示第三方客户端风险，并可一键改用官方客户端（默认开）。
  bool privateMessageWarning = true;
  bool profileTabAvatar = true;
  bool hideReply = false;
  bool hideMedia = false;

  /// 隐藏「动态」页入口：底栏收起动态格，推荐 / 关注 / 热榜信息流整格不再出现。
  bool hideFeedEntry = false;

  /// 信息流卡片头部：吧名放左上还是放右上胶囊。
  ///
  /// `false`（默认）是「左上头像 + 昵称 + 时间，右上吧名胶囊」；`true` 反过来，
  /// 左上换成吧名（点进贴吧），右上胶囊换成用户名（点进主页）。两边各自点自己
  /// 那一侧的名字，开关一翻，点击目标跟着那一边的身份走。
  ///
  /// 只影响带吧名胶囊的卡片：吧页自己的列表本来就不挂吧名，保持默认排法。
  bool cardHeaderForumFirst = false;

  /// 隐藏回帖功能：帖内回复输入条、楼层回复按钮与「回复此楼」菜单全部收起。
  bool hideReplyComposer = false;

  /// 「进吧」页排列：false 为多列网格（原版默认），true 为单列列表。
  bool forumListSingle = false;

  /// 「进吧」关注贴吧排序方式：按等级（默认）/ 未签优先 / 按名称。
  ForumSortMode forumSortMode = ForumSortMode.level;

  /// 常用表情记录（按最近使用倒序存放表情名，最多 16 个）。
  List<String> recentEmoticons = const [];

  /// 评论区（帖子楼层）排版，默认沿用卡片。
  CommentStyle commentStyle = CommentStyle.card;

  /// 评论区的松紧：等比缩放楼间距、楼内留白与卡片内边距（1.0 = 默认）。
  double commentSpacing = 1.0;

  /// 动态页左右滑动切换「推荐 / 关注 / 热榜」。
  bool swipeSwitchFeed = true;

  /// 滚动时自动收起顶栏（关掉后顶栏常驻）。
  bool autoHideBars = true;

  /// 滚动时自动收起底栏（默认关：底栏常驻，不跟着内容滑走）。
  ///
  /// 只影响手机形态的底栏；平板是左侧栏，没有可收起的底栏。
  bool autoHideBottomBar = false;

  /// 评论区（帖子楼层）默认排序：0=正序 / 1=倒序 / 2=最热。
  ///
  /// 与 [defaultSortType] 是两回事——那个是吧内帖子列表的「最新回复 / 最新发布」，
  /// 这个管帖子里楼层的排列。默认正序。
  int commentDefaultSort = 0;

  /// 顶栏常驻：开启后无论怎么滚动，顶栏都不收起（优先于 [autoHideBars]）。
  ///
  /// 底栏另有 [autoHideBottomBar]，不再受这里影响。
  bool keepTopBar = false;

  /// 首页顶部显示「经过贴吧」横滑条。
  bool homeShowHistoryForum = true;

  /// 站外链接一律用内置浏览器打开；关掉后交给系统浏览器。
  bool useWebView = true;

  /// Android 13+ 的预测性返回手势（跟手预览上一页）；关掉后与旧版一致。
  bool predictiveBack = true;

  /// 启动时停在底栏哪一格（按当前可见顺序）：0 首页 / 1 动态 / 2 消息 / 3 我的。
  /// 隐藏「动态」入口后格子会前移，取值超出可见格数时退到第一格。
  int startTab = 0;

  /// 底栏四格的显示顺序（按 [DockTab] 身份持久化，重排后不会错位）。
  List<DockTab> dockTabs = defaultDockTabOrder;

  /// 进入「动态」时默认停在哪个分栏：0 推荐 / 1 关注 / 2 热榜。
  int defaultFeedTab = 0;

  /// 推荐页长时间关闭或切后台后再打开时是否自动刷新（默认关闭，沿用本地快照）。
  FeedAutoRefresh feedAutoRefresh = FeedAutoRefresh.off;

  // 屏蔽总开关
  bool enableBlock = true;
  bool blockVideoThread = false;
  int minPostLevel = 0; // 0 = 不过滤，1..15 = 过滤低于此等级的回复（保留楼主/1楼/白名单/未知等级）
  bool blockPollThread = false;
  bool blockGoodsThread = false;
  bool blockScoreThread = false;
  bool blockLotteryThread = false;

  // 自动签到
  bool autoSign = false;
  int autoSignHour = 9;
  int autoSignMinute = 0;
  bool okSignUseOfficial = true;
  String autoSignLastDate = '';
  String autoSignLastSummary = '';
  List<Map<String, Object?>> okSignLastFailed = const [];

  // 效率工具与智能识别
  bool storeDefaultSeeLz = false;
  bool clipboardQuickJump = true;
  bool smartTextLinks = true;

  // 通知：回复 / 点赞 / @提到 的提醒开关、系统通知栏、前台横幅与自动检查频率
  bool notifyReplies = true;
  bool notifyLikes = true;
  bool notifyAt = true;
  bool notifyBanner = true;
  bool notifySystem = true;
  NotifyInterval notifyInterval = NotifyInterval.fifteen;

  /// 冷启动时是否自动检查应用更新。
  bool autoCheckUpdates = true;

  // 自定义与杂项
  int defaultSortType = 0; // 0 按回复时间 / 1 按发帖时间 / 2 吧内热门
  String feedAnchor = '';
  bool useHttps = true;

  LiquidGlassQuality? get liquidGlassQuality => switch (liquidGlass) {
    LiquidGlassLevel.off => null,
    LiquidGlassLevel.standard => LiquidGlassQuality.standard,
    LiquidGlassLevel.ultra => LiquidGlassQuality.ultra,
  };

  NavigationDockGlassStyle get navigationDockGlassStyle =>
      dockGlassStyle == DockGlassPreset.crystal
      ? NavigationDockGlassStyle.crystal(
          frost: dockFrostAmount,
          refraction: dockRefractionAmount,
        )
      : const NavigationDockGlassStyle.prism();

  /// 底栏外观映射成 prism 的底栏样式。
  ///
  /// 设置层只存自己的 [DockLayout]，不把 UI 包的枚举写进用户数据：以后换
  /// 外观包或改枚举顺序，都不会让用户的底栏形态跟着漂。
  NavigationDockStyle get navigationDockStyle => switch (dockLayout) {
    DockLayout.floating => NavigationDockStyle.floating,
    DockLayout.fixed => NavigationDockStyle.fixed,
  };

  bool get isM3 => uiStyle == UiStyle.material3;

  ColorStyle get activeColorStyle => isM3 ? m3ColorStyle : colorStyle;

  Future<void> setActiveColorStyle(ColorStyle value) =>
      isM3 ? setM3ColorStyle(value) : setColorStyle(value);

  bool _readBool(String key, bool fallback) {
    try {
      return _prefs.getBool(key) ?? fallback;
    } on Object {
      return fallback;
    }
  }

  int _readInt(String key, int fallback) => _readIntOrNull(key) ?? fallback;

  int? _readIntOrNull(String key) {
    try {
      return _prefs.getInt(key);
    } on Object {
      return null;
    }
  }

  double _readDouble(String key, double fallback) {
    try {
      final raw = _prefs.getDouble(key);
      if (raw == null || !raw.isFinite) return fallback;
      return raw;
    } on Object {
      return fallback;
    }
  }

  String _readString(String key, String fallback) =>
      _readStringOrNull(key) ?? fallback;

  String? _readStringOrNull(String key) {
    try {
      return _prefs.getString(key);
    } on Object {
      return null;
    }
  }

  List<String>? _readStringList(String key) {
    try {
      return _prefs.getStringList(key);
    } on Object {
      return null;
    }
  }

  void _load() {
    final uiStyleIdx = _readIntOrNull('ui_style');
    uiStyle = uiStyleIdx == 1 ? UiStyle.material3 : UiStyle.prism;
    pureBlack = _readBool('pure_black', false);
    final contrastIdx = _readIntOrNull('contrast_level');
    contrastLevel = M3ContrastLevel.fromIndex(contrastIdx);
    v2WelcomeShown = _readBool('v2_welcome_shown', false);
    v2StarAsked = _readBool('v2_star_asked', false);
    launchCount = _readInt('launch_count', 0).clamp(0, 1 << 20);
    final m3StyleIdx = _readIntOrNull('m3_color_style');
    m3ColorStyle =
        m3StyleIdx == null ||
            m3StyleIdx < 0 ||
            m3StyleIdx >= ColorStyle.values.length
        ? ColorStyle.expressive
        : ColorStyle.values[m3StyleIdx];
    m3GlassMode = M3GlassMode.fromIndex(_readIntOrNull('m3_glass_mode'));
    m3GlassOpacity = normalizeM3GlassOpacity(
      _readDouble('m3_glass_opacity', M3GlassConfig.defaultOpacity),
    );
    m3GlassBlur = normalizeM3GlassBlur(
      _readDouble('m3_glass_blur', M3GlassConfig.defaultBlurScale),
    );
    m3DockLayout = M3DockLayout.fromIndex(_readIntOrNull('m3_dock_layout'));

    darkMode = _readInt('dark_mode', 0).clamp(0, 2);
    accentColor = _readInt('accent_color', 0);
    final storedPalette = _readStringList('accent_palette');
    accentPalette = storedPalette == null
        ? const []
        : normalizeAccentPalette(storedPalette.map(int.tryParse).nonNulls);
    backgroundImagePath = _readString('background_image_path', '');
    backgroundBlur = normalizeBackgroundBlur(
      _readInt('background_blur', defaultBackgroundBlur),
    );
    backgroundMonet = _readBool('background_monet', false);
    backgroundSeed = _readInt('background_seed', 0);
    backgroundSeedFailed = false;
    final styleIdx = _readInt('color_style', ColorStyle.soft.index);
    colorStyle =
        ColorStyle.values[styleIdx.clamp(0, ColorStyle.values.length - 1)];
    final glassIdx = _readInt('liquid_glass', LiquidGlassLevel.standard.index);
    liquidGlass = LiquidGlassLevel
        .values[glassIdx.clamp(0, LiquidGlassLevel.values.length - 1)];
    cornerScale = _readDouble(
      'corner_scale',
      1.0,
    ).clamp(AppCorners.minScale, AppCorners.maxScale);
    reduceMotion = _readBool('reduce_motion', false);
    topBarGlassEdge = _readBool('top_bar_glass_edge', false);
    final dockIdx = _readInt('dock_glass_style', DockGlassPreset.prism.index);
    dockGlassStyle = DockGlassPreset
        .values[dockIdx.clamp(0, DockGlassPreset.values.length - 1)];
    dockFrostAmount = normalizeDockGlassAmount(
      _readDouble('dock_frost_amount', defaultDockFrostAmount),
    );
    dockRefractionAmount = normalizeDockGlassAmount(
      _readDouble('dock_refraction_amount', defaultDockRefractionAmount),
    );
    final dockLayoutIdx = _readIntOrNull('dock_layout');
    // 没存过、负数或越界（例如降级后读到未来版本的值）一律回到悬浮式，
    // 不用 clamp：越界值被夹到末项会悄悄变成「固定式」。
    dockLayout =
        dockLayoutIdx == null ||
            dockLayoutIdx < 0 ||
            dockLayoutIdx >= DockLayout.values.length
        ? DockLayout.floating
        : DockLayout.values[dockLayoutIdx];
    blurEffects = _readBool('blur_effects', true);
    fontScale = _readDouble('font_scale', 1.0).clamp(0.85, 1.3);
    fontTuning = decodeFontTuning(_readStringOrNull('font_tuning'));
    lineHeightScale = stepLineHeight(_readDouble('line_height_scale', 1.0), 0);
    feedImageSize = FeedImageSize.fromIndex(_readIntOrNull('feed_image_size'));
    final layoutIdx = _readInt('tablet_layout', TabletLayout.auto.index);
    tabletLayout =
        TabletLayout.values[layoutIdx.clamp(0, TabletLayout.values.length - 1)];

    loadOriginImage = _readBool('load_origin_image', false);
    picWatermarkType = _readInt('pic_watermark_type', 0).clamp(0, 2);
    customFontPath = _readStringOrNull('custom_font_path') ?? '';
    customFontName = _readStringOrNull('custom_font_name') ?? '';
    incognitoMode = _readBool('incognito_mode', false);
    dimReadThreads = _readBool('dim_read_threads', true);
    hideIpAddress = _readBool('hide_ip_address', false);
    showBothUsernameAndNickname = _readBool(
      'show_both_username_and_nickname',
      false,
    );
    showThreadAbstract = _readBool('show_thread_abstract', true);
    showSingleLineTitle = _readBool('show_single_line_title', false);
    hideForumSortTip = _readBool('hide_forum_sort_tip', false);
    confirmBeforeLike = _readBool('confirm_before_like', false);
    quickSwitchAccount = _readBool('quick_switch_account', true);
    postOrReplyWarning = _readBool('post_or_reply_warning', true);
    privateMessageWarning = _readBool('private_message_warning', true);
    profileTabAvatar = _readBool('profile_tab_avatar', true);
    hideReply = _readBool('hide_reply', false);
    hideMedia = _readBool('hide_media', false);
    hideFeedEntry = _readBool('hide_feed_entry', false);
    cardHeaderForumFirst = _readBool('card_header_forum_first', false);
    hideReplyComposer = _readBool('hide_reply_composer', false);
    forumListSingle = _readBool('forum_list_single', false);
    final forumSortIdx = _readInt('forum_sort_mode', ForumSortMode.level.index);
    forumSortMode = ForumSortMode
        .values[forumSortIdx.clamp(0, ForumSortMode.values.length - 1)];
    final storedRecentEmos = _readStringList('recent_emoticons');
    recentEmoticons = storedRecentEmos == null
        ? const []
        : storedRecentEmos.where((e) => e.trim().isNotEmpty).take(16).toList();
    final commentIdx = _readInt('comment_style', CommentStyle.card.index);
    commentStyle = CommentStyle
        .values[commentIdx.clamp(0, CommentStyle.values.length - 1)];
    commentSpacing = _readDouble(
      'comment_spacing',
      1.0,
    ).clamp(minCommentSpacing, maxCommentSpacing);
    swipeSwitchFeed = _readBool('swipe_switch_feed', true);
    autoHideBars = _readBool('auto_hide_bars', true);
    autoHideBottomBar = _readBool('auto_hide_bottom_bar', false);
    keepTopBar = _readBool('keep_top_bar', false);
    commentDefaultSort = _readInt('comment_default_sort', 0).clamp(0, 2);
    homeShowHistoryForum = _readBool('home_show_history_forum', true);
    useWebView = _readBool('use_webview', true);
    predictiveBack = _readBool('predictive_back', true);
    startTab = _readInt('start_tab', 0).clamp(0, 3);
    final storedDockTabs = _readStringList('dock_tabs');
    dockTabs = storedDockTabs == null
        ? defaultDockTabOrder
        : normalizeDockTabOrder(storedDockTabs.map(DockTab.byName).nonNulls);
    defaultFeedTab = _readInt('default_feed_tab', 0).clamp(0, 2);
    feedAutoRefresh = FeedAutoRefresh.fromMinutes(
      _readIntOrNull('feed_auto_refresh_minutes'),
    );

    enableBlock = _readBool('enable_block', true);
    blockVideoThread = _readBool('block_video_thread', false);
    minPostLevel = _readInt('min_post_level', 0).clamp(0, 15);
    blockPollThread = _readBool('block_poll_thread', false);
    blockGoodsThread = _readBool('block_goods_thread', false);
    blockScoreThread = _readBool('block_score_thread', false);
    blockLotteryThread = _readBool('block_lottery_thread', false);

    autoSign = _readBool('auto_sign', false);
    autoSignHour = _readInt('auto_sign_hour', 9).clamp(0, 23);
    autoSignMinute = _readInt('auto_sign_minute', 0).clamp(0, 59);
    okSignUseOfficial = _readBool('oksign_use_official', true);
    autoSignLastDate = _readString('auto_sign_last_date', '');
    autoSignLastSummary = _readString('auto_sign_last_summary', '');
    final rawFailed = _readString('oksign_last_failed', '');
    if (rawFailed.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawFailed);
        if (decoded is List) {
          okSignLastFailed = [
            for (final item in decoded)
              if (item is Map)
                {
                  'forumId': (item['forumId'] as num?)?.toInt() ?? 0,
                  'forumName': (item['forumName'] ?? '').toString(),
                  'levelId': (item['levelId'] as num?)?.toInt() ?? 0,
                },
          ];
        }
      } on Object {
        okSignLastFailed = const [];
      }
    } else {
      okSignLastFailed = const [];
    }

    storeDefaultSeeLz = _readBool('store_default_see_lz', false);
    clipboardQuickJump = _readBool('clipboard_quick_jump', true);
    smartTextLinks = _readBool('smart_text_links', true);

    notifyReplies = _readBool('notify_replies', true);
    notifyLikes = _readBool('notify_likes', true);
    notifyAt = _readBool('notify_at', true);
    notifyBanner = _readBool('notify_banner', true);
    notifySystem = _readBool('notify_system', true);
    notifyInterval = NotifyInterval.fromMinutes(
      _readIntOrNull('notify_interval'),
    );
    autoCheckUpdates = _readBool('auto_check_updates', true);

    defaultSortType = _readInt('default_sort_type', 0).clamp(0, 2);
    feedAnchor = _readString('feed_anchor', '');
    useHttps = _readBool('use_https', true);
  }

  Future<void> setUiStyle(UiStyle value) async {
    if (uiStyle == value) return;
    uiStyle = value;
    notifyListeners();
    await _prefs.setInt('ui_style', value.index);
  }

  Future<void> setPureBlack(bool value) async {
    if (pureBlack == value) return;
    pureBlack = value;
    notifyListeners();
    await _prefs.setBool('pure_black', value);
  }

  Future<void> setContrastLevel(M3ContrastLevel value) async {
    if (contrastLevel == value) return;
    contrastLevel = value;
    notifyListeners();
    await _prefs.setInt('contrast_level', value.index);
  }

  Future<void> setV2WelcomeShown(bool value) async {
    if (v2WelcomeShown == value) return;
    v2WelcomeShown = value;
    notifyListeners();
    await _prefs.setBool('v2_welcome_shown', value);
  }

  /// 记一次冷启动，并给出本次要不要弹「求 Star」页。
  ///
  /// 只在进程入口（`main.dart`）调用一次：设置对象自己**不**数启动次数，
  /// 测试里反复构造它、重建 App 都不会把计数推高。
  ///
  /// 触发窗口从第 [v2StarAskLaunch] 次进入开始，且这辈子只给一次：
  /// [markV2StarAsked] 一旦写过，之后每次启动都直接返回 false。
  bool registerLaunch() {
    launchCount += 1;
    _prefs.setInt('launch_count', launchCount);
    starAskDue = launchCount >= v2StarAskLaunch && !v2StarAsked;
    return starAskDue;
  }

  /// 「求 Star」页已经显示过：置位并落盘，之后任何一次启动都不再弹。
  Future<void> markV2StarAsked() async {
    starAskDue = false;
    if (v2StarAsked) return;
    v2StarAsked = true;
    notifyListeners();
    await _prefs.setBool('v2_star_asked', true);
  }

  Future<void> setM3ColorStyle(ColorStyle value) async {
    if (m3ColorStyle == value) return;
    m3ColorStyle = value;
    notifyListeners();
    await _prefs.setInt('m3_color_style', value.index);
  }

  Future<void> setM3GlassMode(M3GlassMode value) async {
    if (m3GlassMode == value) return;
    m3GlassMode = value;
    notifyListeners();
    await _prefs.setInt('m3_glass_mode', value.indexValue);
  }

  Future<void> setM3GlassOpacity(double value) async {
    final next = normalizeM3GlassOpacity(value);
    if ((m3GlassOpacity - next).abs() < 0.001) return;
    m3GlassOpacity = next;
    notifyListeners();
    await _prefs.setDouble('m3_glass_opacity', next);
  }

  Future<void> setM3GlassBlur(double value) async {
    final next = normalizeM3GlassBlur(value);
    if ((m3GlassBlur - next).abs() < 0.001) return;
    m3GlassBlur = next;
    notifyListeners();
    await _prefs.setDouble('m3_glass_blur', next);
  }

  Future<void> applyM3GlassPreset(M3GlassPreset preset) async {
    final changed =
        m3GlassMode != preset.mode ||
        (m3GlassOpacity - preset.opacity).abs() >= 0.001 ||
        (m3GlassBlur - preset.blurScale).abs() >= 0.001;
    if (!changed) return;
    m3GlassMode = preset.mode;
    m3GlassOpacity = preset.opacity;
    m3GlassBlur = preset.blurScale;
    notifyListeners();
    await Future.wait([
      _prefs.setInt('m3_glass_mode', preset.mode.indexValue),
      _prefs.setDouble('m3_glass_opacity', preset.opacity),
      _prefs.setDouble('m3_glass_blur', preset.blurScale),
    ]);
  }

  Future<void> setM3DockLayout(M3DockLayout value) async {
    if (m3DockLayout == value) return;
    m3DockLayout = value;
    notifyListeners();
    await _prefs.setInt('m3_dock_layout', value.indexValue);
  }

  Future<void> setDarkMode(int value) async {
    if (darkMode == value) return;
    darkMode = value;
    notifyListeners();
    await _prefs.setInt('dark_mode', value);
  }

  Future<void> setAccentColor(int value) async {
    if (accentColor == value) return;
    accentColor = value;
    notifyListeners();
    await _prefs.setInt('accent_color', value);
  }

  /// 整盘覆盖（去重、补 alpha、封顶 [maxAccentPaletteColors]）。
  Future<void> setAccentPalette(List<int> colors) async {
    final next = normalizeAccentPalette(colors);
    if (listEquals(next, accentPalette)) return;
    accentPalette = next;
    notifyListeners();
    await _prefs.setStringList('accent_palette', [
      for (final color in next) '$color',
    ]);
  }

  /// 把 [argb] 收进调色盘，返回是否真的新增（已经在盘子里就是 false）。
  ///
  /// 最新的排最前：收藏通常紧接着就要用，放第一个最顺手；满了自然把最早的挤出去。
  Future<bool> addAccentPaletteColor(int argb) async {
    if (argb <= 0) return false;
    final argb32 = argb | 0xFF000000;
    if (accentPalette.contains(argb32)) return false;
    await setAccentPalette([argb32, ...accentPalette]);
    return true;
  }

  Future<void> removeAccentPaletteColor(int argb) async {
    final argb32 = argb | 0xFF000000;
    if (!accentPalette.contains(argb32)) return;
    await setAccentPalette([
      for (final color in accentPalette)
        if (color != argb32) color,
    ]);
  }

  Future<void> clearAccentPalette() => setAccentPalette(const []);

  /// 设置或移除自定义背景图；换图时清掉旧的取色种子以便重新取色。
  Future<void> setBackgroundImage(String path) async {
    final clean = path.trim();
    if (backgroundImagePath == clean &&
        backgroundSeed == 0 &&
        !backgroundSeedFailed) {
      return;
    }
    backgroundImagePath = clean;
    backgroundSeed = 0;
    backgroundSeedFailed = false;
    notifyListeners();
    if (clean.isEmpty) {
      await _prefs.remove('background_image_path');
    } else {
      await _prefs.setString('background_image_path', clean);
    }
    await _prefs.remove('background_seed');
  }

  Future<void> setBackgroundBlur(int value) async {
    final next = normalizeBackgroundBlur(value);
    if (backgroundBlur == next) return;
    backgroundBlur = next;
    notifyListeners();
    await _prefs.setInt('background_blur', next);
  }

  Future<void> setBackgroundMonet(bool value) async {
    if (backgroundMonet == value && (!value || !backgroundSeedFailed)) return;
    backgroundMonet = value;
    backgroundSeedFailed = false;
    notifyListeners();
    await _prefs.setBool('background_monet', value);
  }

  Future<void> setBackgroundSeed(int argb) async {
    final next = argb == 0 ? 0 : (argb | 0xFF000000);
    if (backgroundSeed == next && !backgroundSeedFailed) return;
    backgroundSeed = next;
    backgroundSeedFailed = false;
    notifyListeners();
    if (next == 0) {
      await _prefs.remove('background_seed');
    } else {
      await _prefs.setInt('background_seed', next);
    }
  }

  void markBackgroundSeedFailed() {
    if (backgroundSeedFailed) return;
    backgroundSeedFailed = true;
    notifyListeners();
  }

  Future<void> setColorStyle(ColorStyle value) async {
    if (colorStyle == value) return;
    colorStyle = value;
    notifyListeners();
    await _prefs.setInt('color_style', value.index);
  }

  Future<void> setLiquidGlass(LiquidGlassLevel value) async {
    if (liquidGlass == value) return;
    liquidGlass = value;
    notifyListeners();
    await _prefs.setInt('liquid_glass', value.index);
  }

  /// 改全局圆角比例：按 1% 取整，落在 [AppCorners.minScale]～[AppCorners.maxScale]。
  Future<void> setCornerScale(double value) async {
    final next =
        (value.clamp(AppCorners.minScale, AppCorners.maxScale) * 100).round() /
        100;
    if ((cornerScale - next).abs() < 0.001) return;
    cornerScale = next;
    notifyListeners();
    await _prefs.setDouble('corner_scale', next);
  }

  /// 开关界面动效：立即重建整棵树，落盘供下次冷启动。
  Future<void> setReduceMotion(bool value) async {
    if (reduceMotion == value) return;
    reduceMotion = value;
    notifyListeners();
    await _prefs.setBool('reduce_motion', value);
  }

  /// 开关顶栏玻璃描边。
  Future<void> setTopBarGlassEdge(bool value) async {
    if (topBarGlassEdge == value) return;
    topBarGlassEdge = value;
    notifyListeners();
    await _prefs.setBool('top_bar_glass_edge', value);
  }

  void applyDockGlassStyle(DockGlassPreset value) {
    if (dockGlassStyle == value) return;
    dockGlassStyle = value;
    notifyListeners();
    _prefs.setInt('dock_glass_style', value.index);
  }

  void applyDockFrostAmount(double value) {
    final normalized = normalizeDockGlassAmount(value);
    if ((normalized - dockFrostAmount).abs() < 0.001) return;
    dockFrostAmount = normalized;
    notifyListeners();
    _prefs.setDouble('dock_frost_amount', normalized);
  }

  void applyDockRefractionAmount(double value) {
    final normalized = normalizeDockGlassAmount(value);
    if ((normalized - dockRefractionAmount).abs() < 0.001) return;
    dockRefractionAmount = normalized;
    notifyListeners();
    _prefs.setDouble('dock_refraction_amount', normalized);
  }

  void resetDockGlass() {
    if (dockGlassStyle == DockGlassPreset.prism &&
        (dockFrostAmount - defaultDockFrostAmount).abs() < 0.001 &&
        (dockRefractionAmount - defaultDockRefractionAmount).abs() < 0.001) {
      return;
    }
    dockGlassStyle = DockGlassPreset.prism;
    dockFrostAmount = defaultDockFrostAmount;
    dockRefractionAmount = defaultDockRefractionAmount;
    notifyListeners();
    _prefs
      ..setInt('dock_glass_style', dockGlassStyle.index)
      ..setDouble('dock_frost_amount', dockFrostAmount)
      ..setDouble('dock_refraction_amount', dockRefractionAmount);
  }

  /// 换底栏外观：立即重建主壳，落盘供下次冷启动。
  Future<void> setDockLayout(DockLayout value) async {
    if (dockLayout == value) return;
    dockLayout = value;
    notifyListeners();
    await _prefs.setInt('dock_layout', value.index);
  }

  Future<void> setBlurEffects(bool value) async {
    if (blurEffects == value) return;
    blurEffects = value;
    notifyListeners();
    await _prefs.setBool('blur_effects', value);
  }

  /// 改屏幕形态：立即通知重建，落盘供下次冷启动。
  Future<void> setTabletLayout(TabletLayout value) async {
    if (tabletLayout == value) return;
    tabletLayout = value;
    notifyListeners();
    await _prefs.setInt('tablet_layout', value.index);
  }

  Future<void> setFontScale(double value) async {
    final next = (value.clamp(0.85, 1.3) * 100).round() / 100.0;
    if (fontScale == next) return;
    fontScale = next;
    notifyListeners();
    await _prefs.setDouble('font_scale', fontScale);
  }

  FontTuning tuningOf(FontCategory category) =>
      fontTuning[category] ?? const FontTuning();

  Future<void> setFontTuning(FontCategory category, FontTuning tuning) async {
    if (tuningOf(category) == tuning) return;
    fontTuning = normalizeFontTuning({...fontTuning, category: tuning});
    notifyListeners();
    await _prefs.setString('font_tuning', encodeFontTuning(fontTuning));
  }

  Future<void> adjustFontTuning(
    FontCategory category, {
    int scaleSteps = 0,
    FontWeightChoice? weight,
    int lineHeightSteps = 0,
  }) {
    final current = tuningOf(category);
    return setFontTuning(
      category,
      current.copyWith(
        scale: stepFontTuning(current.scale, scaleSteps),
        weight: weight,
        lineHeight: lineHeightSteps == 0
            ? current.lineHeight
            : stepLineHeight(current.lineHeight, lineHeightSteps),
      ),
    );
  }

  Future<void> resetFontTuning() async {
    if (isDefaultFontTuning(fontTuning)) return;
    fontTuning = defaultFontTuning;
    notifyListeners();
    await _prefs.remove('font_tuning');
  }

  Future<void> setLineHeightScale(double value) async {
    final next = stepLineHeight(value, 0);
    if ((lineHeightScale - next).abs() < 0.001) return;
    lineHeightScale = next;
    notifyListeners();
    await _prefs.setDouble('line_height_scale', next);
  }

  Future<void> setFeedImageSize(FeedImageSize value) async {
    if (feedImageSize == value) return;
    feedImageSize = value;
    notifyListeners();
    await _prefs.setInt('feed_image_size', value.index);
  }

  Future<void> setIncognitoMode(bool value) async {
    if (incognitoMode == value) return;
    incognitoMode = value;
    notifyListeners();
    await _prefs.setBool('incognito_mode', value);
  }

  Future<void> setDimReadThreads(bool value) async {
    if (dimReadThreads == value) return;
    dimReadThreads = value;
    notifyListeners();
    await _prefs.setBool('dim_read_threads', value);
  }

  Future<void> setHideIpAddress(bool value) async {
    if (hideIpAddress == value) return;
    hideIpAddress = value;
    notifyListeners();
    await _prefs.setBool('hide_ip_address', value);
  }

  Future<void> setLoadOriginImage(bool value) async {
    if (loadOriginImage == value) return;
    loadOriginImage = value;
    notifyListeners();
    await _prefs.setBool('load_origin_image', value);
  }

  Future<void> setPicWatermarkType(int value) async {
    final next = value.clamp(0, 2);
    if (picWatermarkType == next) return;
    picWatermarkType = next;
    notifyListeners();
    await _prefs.setInt('pic_watermark_type', picWatermarkType);
  }

  Future<void> setCustomFont({
    required String path,
    required String name,
  }) async {
    customFontPath = path.trim();
    customFontName = name.trim();
    notifyListeners();
    await _prefs.setString('custom_font_path', customFontPath);
    await _prefs.setString('custom_font_name', customFontName);
  }

  Future<void> clearCustomFont() async {
    if (customFontPath.isEmpty && customFontName.isEmpty) return;
    customFontPath = '';
    customFontName = '';
    notifyListeners();
    await _prefs.remove('custom_font_path');
    await _prefs.remove('custom_font_name');
  }

  Future<void> setShowBothUsernameAndNickname(bool value) async {
    if (showBothUsernameAndNickname == value) return;
    showBothUsernameAndNickname = value;
    notifyListeners();
    await _prefs.setBool('show_both_username_and_nickname', value);
  }

  Future<void> setShowThreadAbstract(bool value) async {
    if (showThreadAbstract == value) return;
    showThreadAbstract = value;
    notifyListeners();
    await _prefs.setBool('show_thread_abstract', value);
  }

  Future<void> setShowSingleLineTitle(bool value) async {
    if (showSingleLineTitle == value) return;
    showSingleLineTitle = value;
    notifyListeners();
    await _prefs.setBool('show_single_line_title', value);
  }

  Future<void> setConfirmBeforeLike(bool value) async {
    if (confirmBeforeLike == value) return;
    confirmBeforeLike = value;
    notifyListeners();
    await _prefs.setBool('confirm_before_like', value);
  }

  Future<void> setQuickSwitchAccount(bool value) async {
    if (quickSwitchAccount == value) return;
    quickSwitchAccount = value;
    notifyListeners();
    await _prefs.setBool('quick_switch_account', value);
  }

  Future<void> setPostOrReplyWarning(bool value) async {
    if (postOrReplyWarning == value) return;
    postOrReplyWarning = value;
    notifyListeners();
    await _prefs.setBool('post_or_reply_warning', value);
  }

  Future<void> setPrivateMessageWarning(bool value) async {
    if (privateMessageWarning == value) return;
    privateMessageWarning = value;
    notifyListeners();
    await _prefs.setBool('private_message_warning', value);
  }

  Future<void> setProfileTabAvatar(bool value) async {
    if (profileTabAvatar == value) return;
    profileTabAvatar = value;
    notifyListeners();
    await _prefs.setBool('profile_tab_avatar', value);
  }

  Future<void> setHideReply(bool value) async {
    if (hideReply == value) return;
    hideReply = value;
    notifyListeners();
    await _prefs.setBool('hide_reply', value);
  }

  Future<void> setHideMedia(bool value) async {
    if (hideMedia == value) return;
    hideMedia = value;
    notifyListeners();
    await _prefs.setBool('hide_media', value);
  }

  Future<void> setHideFeedEntry(bool value) async {
    if (hideFeedEntry == value) return;
    hideFeedEntry = value;
    notifyListeners();
    await _prefs.setBool('hide_feed_entry', value);
  }

  /// 切换信息流卡片头部的排法：吧名在左上，或用户名在左上。
  Future<void> setCardHeaderForumFirst(bool value) async {
    if (cardHeaderForumFirst == value) return;
    cardHeaderForumFirst = value;
    notifyListeners();
    await _prefs.setBool('card_header_forum_first', value);
  }

  Future<void> setHideReplyComposer(bool value) async {
    if (hideReplyComposer == value) return;
    hideReplyComposer = value;
    notifyListeners();
    await _prefs.setBool('hide_reply_composer', value);
  }

  Future<void> setForumListSingle(bool value) async {
    if (forumListSingle == value) return;
    forumListSingle = value;
    notifyListeners();
    await _prefs.setBool('forum_list_single', value);
  }

  Future<void> setForumSortMode(ForumSortMode value) async {
    if (forumSortMode == value) return;
    forumSortMode = value;
    notifyListeners();
    await _prefs.setInt('forum_sort_mode', value.index);
  }

  /// 记录刚点过的表情名，置顶到「最近常用」（去重，最多保留 16 个）。
  Future<void> recordRecentEmoticon(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final next = <String>[
      clean,
      for (final item in recentEmoticons)
        if (item != clean) item,
    ].take(16).toList();
    if (listEquals(next, recentEmoticons)) return;
    recentEmoticons = next;
    notifyListeners();
    await _prefs.setStringList('recent_emoticons', next);
  }

  Future<void> setCommentStyle(CommentStyle value) async {
    if (commentStyle == value) return;
    commentStyle = value;
    notifyListeners();
    await _prefs.setInt('comment_style', value.index);
  }

  /// 改评论区松紧：按 5% 取整，落在 [minCommentSpacing]～[maxCommentSpacing]。
  Future<void> setCommentSpacing(double value) async {
    final next =
        (value.clamp(minCommentSpacing, maxCommentSpacing) * 100).round() / 100;
    if ((commentSpacing - next).abs() < 0.001) return;
    commentSpacing = next;
    notifyListeners();
    await _prefs.setDouble('comment_spacing', next);
  }

  Future<void> setSwipeSwitchFeed(bool value) async {
    if (swipeSwitchFeed == value) return;
    swipeSwitchFeed = value;
    notifyListeners();
    await _prefs.setBool('swipe_switch_feed', value);
  }

  Future<void> setHomeShowHistoryForum(bool value) async {
    if (homeShowHistoryForum == value) return;
    homeShowHistoryForum = value;
    notifyListeners();
    await _prefs.setBool('home_show_history_forum', value);
  }

  Future<void> setUseWebView(bool value) async {
    if (useWebView == value) return;
    useWebView = value;
    notifyListeners();
    await _prefs.setBool('use_webview', value);
  }

  Future<void> setPredictiveBack(bool value) async {
    if (predictiveBack == value) return;
    predictiveBack = value;
    notifyListeners();
    await _prefs.setBool('predictive_back', value);
  }

  Future<void> setAutoHideBars(bool value) async {
    if (autoHideBars == value) return;
    autoHideBars = value;
    notifyListeners();
    await _prefs.setBool('auto_hide_bars', value);
  }

  Future<void> setAutoHideBottomBar(bool value) async {
    if (autoHideBottomBar == value) return;
    autoHideBottomBar = value;
    notifyListeners();
    await _prefs.setBool('auto_hide_bottom_bar', value);
  }

  Future<void> setKeepTopBar(bool value) async {
    if (keepTopBar == value) return;
    keepTopBar = value;
    notifyListeners();
    await _prefs.setBool('keep_top_bar', value);
  }

  Future<void> setCommentDefaultSort(int value) async {
    final next = value.clamp(0, 2);
    if (commentDefaultSort == next) return;
    commentDefaultSort = next;
    notifyListeners();
    await _prefs.setInt('comment_default_sort', next);
  }

  /// 顶栏是否允许随滚动收起：两个开关都放开才收。
  bool get topBarHidesOnScroll => autoHideBars && !keepTopBar;

  /// 底栏是否允许随滚动收起（只有手机形态有底栏）。
  bool get bottomBarHidesOnScroll => autoHideBottomBar;

  /// 是否有任意一只栏要随滚动收起。
  ///
  /// 各页的滚动监听按这个开关启用：两只栏共用一个「滚到深处」的状态，
  /// 到底藏顶栏还是藏底栏由各自的渲染按 [topBarHidesOnScroll] /
  /// [bottomBarHidesOnScroll] 再筛一次。只开底栏时顶栏不能跟着一起走。
  bool get chromeHidesOnScroll => topBarHidesOnScroll || bottomBarHidesOnScroll;

  Future<void> setStartTab(int value) async {
    final next = value.clamp(0, 3);
    if (startTab == next) return;
    startTab = next;
    notifyListeners();
    await _prefs.setInt('start_tab', startTab);
  }

  Future<void> setDockTabs(List<DockTab> order) async {
    final next = normalizeDockTabOrder(order);
    if (listEquals(next, dockTabs)) return;
    dockTabs = next;
    notifyListeners();
    await _prefs.setStringList('dock_tabs', [for (final tab in next) tab.name]);
  }

  Future<void> resetDockTabs() => setDockTabs(defaultDockTabOrder);

  /// 实际渲染到底栏的格子：隐藏「动态」入口时把它从顺序里剔掉。
  ///
  /// [dockTabs] 仍然保存完整四格顺序，关掉开关后原位置立刻回来。
  List<DockTab> get visibleDockTabs => hideFeedEntry
      ? [
          for (final tab in dockTabs)
            if (tab != DockTab.feed) tab,
        ]
      : dockTabs;

  /// 底栏是否还留着「动态」这一格。
  bool get hasFeedEntry => !hideFeedEntry;

  Future<void> setDefaultFeedTab(int value) async {
    final next = value.clamp(0, 2);
    if (defaultFeedTab == next) return;
    defaultFeedTab = next;
    notifyListeners();
    await _prefs.setInt('default_feed_tab', defaultFeedTab);
  }

  Future<void> setFeedAutoRefresh(FeedAutoRefresh value) async {
    if (feedAutoRefresh == value) return;
    feedAutoRefresh = value;
    notifyListeners();
    await _prefs.setInt('feed_auto_refresh_minutes', value.minutes);
  }

  Future<void> setEnableBlock(bool value) async {
    if (enableBlock == value) return;
    enableBlock = value;
    notifyListeners();
    await _prefs.setBool('enable_block', value);
  }

  Future<void> setBlockVideoThread(bool value) async {
    if (blockVideoThread == value) return;
    blockVideoThread = value;
    notifyListeners();
    await _prefs.setBool('block_video_thread', value);
  }

  Future<void> setMinPostLevel(int value) async {
    final next = value.clamp(0, 15);
    if (minPostLevel == next) return;
    minPostLevel = next;
    notifyListeners();
    await _prefs.setInt('min_post_level', next);
  }

  Future<void> setBlockPollThread(bool value) async {
    if (blockPollThread == value) return;
    blockPollThread = value;
    notifyListeners();
    await _prefs.setBool('block_poll_thread', value);
  }

  Future<void> setBlockGoodsThread(bool value) async {
    if (blockGoodsThread == value) return;
    blockGoodsThread = value;
    notifyListeners();
    await _prefs.setBool('block_goods_thread', value);
  }

  Future<void> setBlockScoreThread(bool value) async {
    if (blockScoreThread == value) return;
    blockScoreThread = value;
    notifyListeners();
    await _prefs.setBool('block_score_thread', value);
  }

  Future<void> setBlockLotteryThread(bool value) async {
    if (blockLotteryThread == value) return;
    blockLotteryThread = value;
    notifyListeners();
    await _prefs.setBool('block_lottery_thread', value);
  }

  Future<void> setAutoSign(bool value) async {
    if (autoSign == value) return;
    autoSign = value;
    notifyListeners();
    await _prefs.setBool('auto_sign', value);
  }

  Future<void> setAutoSignTime(int hour, int minute) async {
    autoSignHour = hour.clamp(0, 23);
    autoSignMinute = minute.clamp(0, 59);
    notifyListeners();
    await _prefs.setInt('auto_sign_hour', autoSignHour);
    await _prefs.setInt('auto_sign_minute', autoSignMinute);
  }

  Future<void> setOkSignUseOfficial(bool value) async {
    if (okSignUseOfficial == value) return;
    okSignUseOfficial = value;
    notifyListeners();
    await _prefs.setBool('oksign_use_official', value);
  }

  Future<void> setOkSignLastFailed(List<Map<String, Object?>> forums) async {
    okSignLastFailed = List.unmodifiable(forums);
    notifyListeners();
    if (forums.isEmpty) {
      await _prefs.remove('oksign_last_failed');
    } else {
      await _prefs.setString('oksign_last_failed', jsonEncode(forums));
    }
  }

  Future<void> setStoreDefaultSeeLz(bool value) async {
    if (storeDefaultSeeLz == value) return;
    storeDefaultSeeLz = value;
    notifyListeners();
    await _prefs.setBool('store_default_see_lz', value);
  }

  Future<void> setClipboardQuickJump(bool value) async {
    if (clipboardQuickJump == value) return;
    clipboardQuickJump = value;
    notifyListeners();
    await _prefs.setBool('clipboard_quick_jump', value);
  }

  Future<void> setSmartTextLinks(bool value) async {
    if (smartTextLinks == value) return;
    smartTextLinks = value;
    notifyListeners();
    await _prefs.setBool('smart_text_links', value);
  }

  /// 记录最近一次自动签到的日期（`YYYY-MM-DD`）与结果摘要，用于每日去重与设置页展示。
  Future<void> recordAutoSignResult({
    required String date,
    required String summary,
  }) async {
    autoSignLastDate = date;
    autoSignLastSummary = summary;
    notifyListeners();
    await _prefs.setString('auto_sign_last_date', date);
    await _prefs.setString('auto_sign_last_summary', summary);
  }

  /// 后台 isolate 落盘后重读磁盘状态，保证前台 UI 立即同步。
  Future<void> reloadFromDisk() async {
    await _prefs.reload();
    _load();
    notifyListeners();
  }

  Future<void> setNotifyReplies(bool value) async {
    if (notifyReplies == value) return;
    notifyReplies = value;
    notifyListeners();
    await _prefs.setBool('notify_replies', value);
  }

  Future<void> setNotifyAt(bool value) async {
    if (notifyAt == value) return;
    notifyAt = value;
    notifyListeners();
    await _prefs.setBool('notify_at', value);
  }

  Future<void> setNotifyLikes(bool value) async {
    if (notifyLikes == value) return;
    notifyLikes = value;
    notifyListeners();
    await _prefs.setBool('notify_likes', value);
  }

  Future<void> setNotifyBanner(bool value) async {
    if (notifyBanner == value) return;
    notifyBanner = value;
    notifyListeners();
    await _prefs.setBool('notify_banner', value);
  }

  Future<void> setNotifySystem(bool value) async {
    if (notifySystem == value) return;
    notifySystem = value;
    notifyListeners();
    await _prefs.setBool('notify_system', value);
  }

  Future<void> setNotifyInterval(NotifyInterval value) async {
    if (notifyInterval == value) return;
    notifyInterval = value;
    notifyListeners();
    await _prefs.setInt('notify_interval', value.minutes);
  }

  Future<void> setAutoCheckUpdates(bool value) async {
    if (autoCheckUpdates == value) return;
    autoCheckUpdates = value;
    notifyListeners();
    await _prefs.setBool('auto_check_updates', value);
  }

  Future<void> setDefaultSortType(int value) async {
    final next = value.clamp(0, 2);
    if (defaultSortType == next) return;
    defaultSortType = next;
    notifyListeners();
    await _prefs.setInt('default_sort_type', defaultSortType);
  }

  Future<void> setFeedAnchor(String value) async {
    feedAnchor = value;
    await _prefs.setString('feed_anchor', value);
  }

  Future<void> setUseHttps(bool value) async {
    if (useHttps == value) return;
    useHttps = value;
    notifyListeners();
    await _prefs.setBool('use_https', value);
  }
}
