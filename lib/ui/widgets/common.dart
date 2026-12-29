import 'dart:ui' show ImageFilter;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../data/native_http.dart';
import '../../data/settings.dart';
import '../chrome.dart';
import 'glyphs.dart';
import 'press_scale.dart';

/// 去掉 Dart 异常的英文前缀，并把常见网络错误翻成易懂中文。
String cleanError(Object error) {
  if (error is DioException) {
    return _cleanDioError(error);
  }
  var s = error.toString().trim();
  for (final prefix in const [
    'Bad state: ',
    'Invalid argument(s): ',
    'FormatException: ',
    'Exception: ',
  ]) {
    if (s.startsWith(prefix)) {
      s = s.substring(prefix.length).trim();
    }
  }
  return s;
}

String _cleanDioError(DioException error) {
  final host = error.requestOptions.uri.host;
  final hostSuffix = host.isEmpty ? '' : '（$host）';
  return switch (error.type) {
    DioExceptionType.connectionTimeout =>
      '连接超时$hostSuffix，请检查网络、代理或系统无线数据权限',
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.transformTimeout => '网络响应超时$hostSuffix，请稍后重试',
    DioExceptionType.badCertificate =>
      'HTTPS 证书校验失败$hostSuffix，请检查系统时间或代理证书',
    DioExceptionType.cancel => '请求已取消',
    DioExceptionType.badResponse =>
      error.response?.statusCode != null
          ? '服务器返回异常（HTTP ${error.response!.statusCode}）'
          : '服务器返回异常，请稍后重试',
    DioExceptionType.connectionError => _cleanConnectionError(
      error.error,
      hostSuffix,
    ),
    DioExceptionType.unknown =>
      error.error != null && !identical(error.error, error)
          ? cleanError(error.error!)
          : '网络请求失败$hostSuffix，请稍后重试',
  };
}

String _cleanConnectionError(Object? cause, String hostSuffix) {
  if (cause is IosNativeHttpException) {
    return switch (cause.code) {
      'data_not_allowed' =>
        '未授予联网权限，请在系统「设置 → Tieba Frosted → 无线数据」中开启',
      'not_connected' => '当前无网络连接，请检查 Wi-Fi / 蜂窝网络或系统无线数据权限',
      'dns_error' => '域名解析失败$hostSuffix，请检查网络、DNS 或代理设置',
      'ats_blocked' => '系统安全策略拦截了明文 HTTP 请求$hostSuffix',
      _ => '网络连接失败$hostSuffix，请检查网络或代理设置',
    };
  }
  return '网络连接失败$hostSuffix，请检查网络或代理设置';
}

void showFrostedToast(
  BuildContext context,
  String message, {
  BannerLevel level = BannerLevel.info,
}) {
  if (message.trim().isEmpty) return;
  BannerHost.maybeOf(context)?.show(message, level: level);
}

Future<bool?> showFrostedConfirm(
  BuildContext context, {
  required String title,
  String? message,
  String confirmText = '确定',
  String cancelText = '取消',
  bool destructive = false,
}) {
  return showFloatingDialog<bool>(
    context: context,
    child: AlertDialog(
      title: title,
      destructive: destructive,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelText),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmText),
        ),
      ],
      child: message == null
          ? null
          : Text(
              message,
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
    ),
  );
}

Future<String?> showFrostedInputDialog(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = '',
  bool multiline = false,
  String confirmText = '确定',
}) {
  return showFloatingDialog<String>(
    context: context,
    child: _FrostedInputDialog(
      title: title,
      initial: initial,
      hint: hint,
      multiline: multiline,
      confirmText: confirmText,
    ),
  );
}

class _FrostedInputDialog extends StatefulWidget {
  const _FrostedInputDialog({
    required this.title,
    required this.initial,
    required this.hint,
    required this.multiline,
    required this.confirmText,
  });

  final String title;
  final String initial;
  final String hint;
  final bool multiline;
  final String confirmText;

  @override
  State<_FrostedInputDialog> createState() => _FrostedInputDialogState();
}

class _FrostedInputDialogState extends State<_FrostedInputDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: widget.title,
      hasFields: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(onPressed: _submit, child: Text(widget.confirmText)),
      ],
      child: TextField(
        controller: _controller,
        autofocus: true,
        minLines: widget.multiline ? 3 : 1,
        maxLines: widget.multiline ? 6 : 1,
        decoration: InputDecoration(hintText: widget.hint),
        onSubmitted: (_) => _submit(),
      ),
    );
  }
}

class FrostedChoice<T> {
  const FrostedChoice({
    required this.value,
    required this.label,
    this.subtitle,
    this.leading,
    this.selected = false,
    this.destructive = false,
  });

  final T value;
  final String label;
  final String? subtitle;
  final Widget? leading;
  final bool selected;
  final bool destructive;
}

/// 统一超椭圆按压面：封装 prism_ui 的 PressSurface。
class FrostedTapSurface extends StatelessWidget {
  const FrostedTapSurface({
    super.key,
    required this.child,
    this.onPressed,
    this.onLongPress,
    this.radius = AppCorner.md,
    this.fill = const Color(0x00000000),
    this.pill = false,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final double radius;
  final Color fill;
  final bool pill;

  @override
  Widget build(BuildContext context) {
    final shape = styleShape(context, radius, isFull: pill);
    Widget inner = PressSurface(
      fill: fill,
      shape: shape,
      look: context.isM3 ? PressLook.ink : PressLook.ink,
      onPressed: onPressed,
      child: child,
    );
    if (onLongPress != null) {
      inner = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: onLongPress,
        child: inner,
      );
    }
    return inner;
  }
}

/// 可点击的列表行：严格使用超椭圆形状，无裸 Material Border。
class FrostedListRow extends StatelessWidget {
  const FrostedListRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onPressed,
  });

  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final row = ListRow(
      leading: leading,
      title: title,
      subtitle: subtitle,
      trailing: trailing,
    );
    if (onPressed == null) return row;
    return PressSurface(
      fill: const Color(0x00000000),
      shape: AppShape.none,
      onPressed: onPressed,
      child: row,
    );
  }
}

/// 选项列表弹窗（绕过 SnapSheet 高内容 hold 缺陷，走 showFloatingDialog）。
Future<T?> showFrostedChoices<T>(
  BuildContext context, {
  required String title,
  required List<FrostedChoice<T>> choices,
}) {
  return showFloatingDialog<T>(
    context: context,
    child: AlertDialog(
      title: title,
      showRim: false,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in choices)
            FrostedTapSurface(
              onPressed: () => Navigator.of(context).pop(c.value),
              radius: AppCorner.md,
              fill: c.selected
                  ? (context.isM3
                        ? context.colorScheme.secondaryContainer
                        : context.colorScheme.primary.withValues(alpha: 0.12))
                  : const Color(0x00000000),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    if (c.leading != null) ...[
                      c.leading!,
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.label,
                            style: AppTextStyle.body
                                .of(context)
                                .copyWith(
                                  color: c.destructive
                                      ? context.colorScheme.error
                                      : context.colorScheme.onSurface,
                                  fontWeight: c.selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                          ),
                          if (c.subtitle != null && c.subtitle!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              c.subtitle!,
                              style: AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(
                                    color: context.colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (c.selected)
                      GlyphIcon(
                        Glyphs.check,
                        size: 18,
                        color: context.colorScheme.primary,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class FrostedBlurBar extends StatelessWidget {
  const FrostedBlurBar({
    super.key,
    required this.child,
    this.scrolledUnder,
    this.isBottomBar = false,
  });

  final Widget child;
  final bool? scrolledUnder;
  final bool isBottomBar;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    if (context.isM3) {
      final hasBackdrop = context.hasBackdrop;
      final under = isBottomBar || (scrolledUnder ?? ScrolledUnderScope.of(context));
      if (context.isM3GlassOn) {
        return M3GlassSurface(
          tier: M3GlassTier.chrome,
          baseColor: under ? scheme.surfaceContainer : scheme.surface,
          baseAlpha: isBottomBar
              ? 0.76
              : (under ? 0.74 : (hasBackdrop ? 0.60 : null)),
          baseSigma: isBottomBar
              ? 18.0
              : (under ? 16.0 : (hasBackdrop ? 10.0 : 0.0)),
          active: isBottomBar || under || hasBackdrop,
          borderEdges: isBottomBar
              ? M3GlassBorderEdges.top
              : M3GlassBorderEdges.bottom,
          enableSheen: false,
          child: child,
        );
      }
      final target = under ? scheme.surfaceContainer : scheme.surface;
      final side = under && target.a < 0.999
          ? Border(
              top: isBottomBar
                  ? BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.25),
                    )
                  : BorderSide.none,
              bottom: !isBottomBar
                  ? BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.25),
                    )
                  : BorderSide.none,
            )
          : null;
      return AnimatedContainer(
        duration: context.motionDuration(M3Motion.scrolledUnderDuration),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(color: target, border: side),
        child: child,
      );
    }
    final tint = SurfaceLevel.page.colorOf(scheme);
    final blur = context.select<FrostedSettings, bool>((s) => s.blurEffects);
    if (!blur) return ColoredBox(color: tint, child: child);
    // sigma 12 在高分屏上保持柔和毛玻璃感，同时显著降低逐帧回读模糊开销；
    // 外层隔离 RepaintBoundary，阻断顶/底栏与下方列表的重绘扩散。
    return RepaintBoundary(
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: ColoredBox(
            color: tint.withValues(
              alpha: scheme.brightness == Brightness.dark ? 0.72 : 0.76,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class FrostedFloatingGlassBar extends StatelessWidget {
  const FrostedFloatingGlassBar({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final blurEnabled = context.select<FrostedSettings, bool>(
      (s) => s.blurEffects,
    );

    final glassEnabled =
        LiquidGlassScope.of(context) && blurEnabled;

    final radius = BorderRadius.circular(28);

    final Widget surface;

    if (glassEnabled) {
      surface = LiquidGlass(
        style: LiquidGlassStyle.crystalBar(
          scheme,
          frost: 0.12,
          refraction: 0.85,
          haze: 0.05,
          hazeBlur: 1,
        ),
        borderRadius: radius,
        shadows: [
          BoxShadow(
            color: scheme.shadow.withValues(
              alpha: scheme.brightness == Brightness.dark
                  ? 0.24
                  : 0.10,
            ),
            blurRadius: 18,
            offset: const Offset(0, 5),
          ),
        ],
        child: child,
      );
    } else {
      surface = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 4,
            sigmaY: 4,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surface.withValues(
                alpha: scheme.brightness == Brightness.dark
                    ? 0.34
                    : 0.38,
              ),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.20),
              ),
            ),
            child: child,
          ),
        ),
      );
    }

    final bottom = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        8,
        12,
        bottom + 12,
      ),
      child: surface,
    );
  }
}


/// 顶栏的液态玻璃壳：与底栏共用同一套档位、风格、磨砂与折射。
///
/// Material 3 Expressive 下绕过液态玻璃与模糊，直接走 Scrolled-Under Tonal 变色。
class FrostedGlassBar extends StatelessWidget {
  const FrostedGlassBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.isM3) {
      return FrostedBlurBar(child: child);
    }
    final (
      :liquidGlass,
      :blurEffects,
      :dockGlassStyle,
      :dockFrostAmount,
      :dockRefractionAmount,
      :topBarGlassEdge,
    ) = context
        .select<
          FrostedSettings,
          ({
            LiquidGlassLevel liquidGlass,
            bool blurEffects,
            DockGlassPreset dockGlassStyle,
            double dockFrostAmount,
            double dockRefractionAmount,
            bool topBarGlassEdge,
          })
        >(
          (s) => (
            liquidGlass: s.liquidGlass,
            blurEffects: s.blurEffects,
            dockGlassStyle: s.dockGlassStyle,
            dockFrostAmount: s.dockFrostAmount,
            dockRefractionAmount: s.dockRefractionAmount,
            topBarGlassEdge: s.topBarGlassEdge,
          ),
        );
    final glassHost = LiquidGlassScope.of(context);
    if (!glassHost || !blurEffects || liquidGlass == LiquidGlassLevel.off) {
      return FrostedBlurBar(child: child);
    }
    final scheme = context.colorScheme;
    final base = dockGlassStyle == DockGlassPreset.crystal
        ? LiquidGlassStyle.crystalBar(
            scheme,
            frost: dockFrostAmount,
            refraction: dockRefractionAmount,
            haze: 0.05,
            hazeBlur: 1,
          )
        : LiquidGlassStyle.pill(scheme);
    // 顶栏贴着屏幕上沿，默认不要描边：暗色下全宽玻璃的折射/斜面会在下沿
    // 拉出一条亮线。想看亮边可以在设置里打开。
    final style = topBarGlassEdge ? base : base.withoutEdge();
    // 顶栏贴住屏幕上沿，四条边都是直角：它是一条栏，不是卡片。
    return RepaintBoundary(
      child: LiquidGlass(
        style: style,
        borderRadius: BorderRadius.zero,
        shadows: [
          BoxShadow(
            color: scheme.shadow.withValues(
              alpha: scheme.brightness == Brightness.dark ? 0.22 : 0.08,
            ),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
        child: child,
      ),
    );
  }
}

/// 可滑出隐藏的栏壳：完全移出视口后自动 [Offstage]，把内部 [BackdropFilter] /
/// 液态玻璃从合成树中撤掉，避免隐藏期间仍参与每帧光栅合成。
class FrostedSlideHidden extends StatefulWidget {
  const FrostedSlideHidden({
    super.key,
    required this.hidden,
    required this.child,
    this.offset = const Offset(0, -1),
    this.duration = const Duration(milliseconds: 220),
    this.curve = Curves.easeOutCubic,
  });

  final bool hidden;
  final Widget child;
  final Offset offset;
  final Duration duration;
  final Curve curve;

  @override
  State<FrostedSlideHidden> createState() => _FrostedSlideHiddenState();
}

class _FrostedSlideHiddenState extends State<FrostedSlideHidden> {
  late bool _offstage = widget.hidden;

  @override
  void didUpdateWidget(covariant FrostedSlideHidden oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.hidden && _offstage) {
      _offstage = false;
    } else if (widget.hidden &&
        widget.duration == Duration.zero &&
        !_offstage) {
      _offstage = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Offstage(
      offstage: _offstage,
      child: AnimatedSlide(
        offset: widget.hidden ? widget.offset : Offset.zero,
        duration: widget.duration,
        curve: widget.curve,
        onEnd: () {
          if (widget.hidden && !_offstage && mounted) {
            setState(() => _offstage = true);
          }
        },
        child: widget.child,
      ),
    );
  }
}

class FrostedAppBar extends StatelessWidget implements PreferredSizeWidget {
  const FrostedAppBar({
    super.key,
    required this.title,
    this.leading,
    this.actions = const [],
    this.titleTextStyle,
    this.titleSpacing,
    this.toolbarHeight,
    this.centerTitle = false,
    this.hidden = false,
    this.bindChrome = false,
    this.hiddenListenable,
  });

  final Widget? title;
  final Widget? leading;
  final List<Widget> actions;
  final TextStyle? titleTextStyle;

  /// 标题与 leading / actions 之间的间距；不传时用 NavigationToolbar 的默认值
  /// （16dp）。搜索页那种「返回键 + 搜索框 + 搜索」自己排一行的顶栏要把它压到 0，
  /// 否则搜索框前面会白白多出十几 dp。
  final double? titleSpacing;
  final double? toolbarHeight;
  final bool centerTitle;
  final bool hidden;

  /// 为 true 时内部自动订阅 [ChromeController.hidden]，避免主页面滚动隐藏顶栏时重建整个列表树。
  final bool bindChrome;

  /// 页内局部隐藏状态监听（如帖子详情页）：切换显隐时仅重建顶栏本身，不触发页面列表重建。
  final ValueListenable<bool>? hiddenListenable;

  @override
  Size get preferredSize => Size.fromHeight(toolbarHeight ?? pageToolbarHeight);

  double _resolvedHeight(BuildContext context) =>
      toolbarHeight ?? (context.isM3 ? m3ToolbarHeight : pageToolbarHeight);

  Widget _wrapHidden(BuildContext context, bool isHidden, Widget bar) {
    final disabled = context.disableAnimations;
    return IgnorePointer(
      ignoring: isHidden,
      child: FrostedSlideHidden(
        hidden: isHidden,
        duration: disabled ? Duration.zero : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: bar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bar = FrostedGlassBar(
      child: AppBar(
        leading: leading,
        title: title,
        actions: actions,
        centerTitle: centerTitle,
        titleSpacing: titleSpacing,
        titleTextStyle: titleTextStyle,
        toolbarHeight: _resolvedHeight(context),
        clipBehavior: Clip.none,
      ),
    );
    final listenable = hiddenListenable;
    if (listenable != null) {
      return ValueListenableBuilder<bool>(
        valueListenable: listenable,
        child: bar,
        builder: (context, isHidden, child) =>
            _wrapHidden(context, isHidden, child!),
      );
    }
    final isHidden = bindChrome
        // 两只栏共用一个滚动状态：这里再按「顶栏自动隐藏」筛一次，
        // 只开了底栏自动隐藏时顶栏不能跟着收起。
        ? context.select<ChromeController, bool>((c) => c.hidden) &&
              context.select<FrostedSettings, bool>(
                (s) => s.topBarHidesOnScroll,
              )
        : hidden;
    return _wrapHidden(context, isHidden, bar);
  }
}

/// 上下栏滑动隐藏触发器（带方向累积迟滞防抖，消除手指微抖导致的顶/底栏抽搐）。
class ChromeScrollListener extends StatefulWidget {
  const ChromeScrollListener({
    super.key,
    required this.onHiddenChanged,
    required this.child,
    this.hideAfterPixels = 240.0,
    this.enabled = true,
  });

  final ValueChanged<bool> onHiddenChanged;
  final Widget child;
  final double hideAfterPixels;

  /// 关闭后不再随滚动收起顶栏与底栏（设置里的「滚动时自动隐藏顶栏与底栏」）。
  final bool enabled;

  @override
  State<ChromeScrollListener> createState() => _ChromeScrollListenerState();
}

class _ChromeScrollListenerState extends State<ChromeScrollListener> {
  static const _hideThreshold = 24.0;
  static const _showThreshold = -16.0;

  double _lastPixels = 0;
  double _scrollAccum = 0;
  bool _unscrollResetQueued = false;

  @override
  void didUpdateWidget(ChromeScrollListener oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 开关一关就把栏放回来，不用等下一次滚动。
    //
    // 延到本帧之后再通知：didUpdateWidget 跑在父级 build 里，直接
    // notifyListeners 会把 Provider 标脏，触发「build 期间 setState」。
    if (oldWidget.enabled && !widget.enabled) {
      _scrollAccum = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onHiddenChanged(false);
      });
    }
  }

  bool _onNotification(ScrollNotification notification) {
    if (!widget.enabled) {
      // 关闭时不再回调：真正把栏放回来的是 didUpdateWidget 那次
      // （延到帧后），滚动通知里 notify 可能撞上布局阶段。
      _scrollAccum = 0;
      return false;
    }
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification is ScrollStartNotification) {
      _lastPixels = notification.metrics.pixels;
      _scrollAccum = 0;
    } else if (notification is ScrollUpdateNotification) {
      final metrics = notification.metrics;
      final pixels = metrics.pixels;
      final delta = notification.scrollDelta ?? (pixels - _lastPixels);
      _lastPixels = pixels;
      if (pixels <= 8) {
        _scrollAccum = 0;
        widget.onHiddenChanged(false);
        return false;
      }
      if (pixels < metrics.minScrollExtent ||
          pixels > metrics.maxScrollExtent) {
        _scrollAccum = 0;
        return false;
      }
      if ((delta > 0 && _scrollAccum < 0) || (delta < 0 && _scrollAccum > 0)) {
        _scrollAccum = 0;
      }
      _scrollAccum += delta;
      if (_scrollAccum > _hideThreshold && pixels > widget.hideAfterPixels) {
        _scrollAccum = 0;
        widget.onHiddenChanged(true);
      } else if (_scrollAccum < _showThreshold) {
        _scrollAccum = 0;
        widget.onHiddenChanged(false);
      }
    } else if (notification is ScrollEndNotification) {
      _scrollAccum = 0;
      if (notification.metrics.pixels <= 8) {
        widget.onHiddenChanged(false);
      }
    }
    return false;
  }

  bool _onMetricsNotification(ScrollMetricsNotification notification) {
    if (!widget.enabled || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    // 列表不足一屏（无法滚动）时确保顶/底栏可见，避免被先前状态卡死在隐藏态。
    if (notification.metrics.maxScrollExtent <= 0 &&
        notification.metrics.pixels <= 8 &&
        !_unscrollResetQueued) {
      _unscrollResetQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _unscrollResetQueued = false;
        if (!mounted || !widget.enabled) return;
        widget.onHiddenChanged(false);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onMetricsNotification,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onNotification,
        child: widget.child,
      ),
    );
  }
}

class FrostedPage extends StatelessWidget {
  const FrostedPage({
    super.key,
    required this.title,
    required this.body,
    this.titleWidget,
    this.actions = const [],
    this.leading,
    this.foot,
    this.footActions,
    this.footHidden = false,
    this.centerTitle = false,
    this.hidden = false,
    this.hiddenListenable,
    this.resizeToAvoidBottomInset,
  });

  final String title;

  /// 顶栏标题的富版本（如帖子页可点击的吧名胶囊）；给了就不再用 [title] 起纯文本。
  final Widget? titleWidget;
  final Widget body;
  final List<Widget> actions;
  final Widget? leading;
  final Widget? foot;
  final Widget? footActions;

  /// 把 [foot] 移出视野而不改变 body 的布局位置（滚动隐藏用）。
  final bool footHidden;
  final bool centerTitle;
  final bool hidden;

  /// 局部驱动顶栏与底栏同步滑出隐藏，避免滚动显隐时触发整页重建。
  final ValueListenable<bool>? hiddenListenable;
  final bool? resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    return PrismScaffold(
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      bar: FrostedAppBar(
        leading: leading ?? const FrostedBackButton(),
        title:
            titleWidget ??
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        titleTextStyle: AppTextStyle.title3
            .of(context)
            .copyWith(
              color: context.colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
        actions: actions,
        centerTitle: centerTitle,
        hidden: hidden,
        hiddenListenable: hiddenListenable,
      ),
      body: body,
      // [hiddenListenable] 只收顶栏：底栏常驻，滚动时不让它滑走
      // （帖子详情页的回复入口、吧内排序都在底栏上）。
      foot: foot,
      footHidden: footHidden,
      footActions: footActions,
    );
  }
}

class FrostedBackButton extends StatelessWidget {
  const FrostedBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
      tooltip: '返回',
      icon: const GlyphIcon(Glyphs.chevronBack, size: 24),
    );
  }
}

double pageTopInset(BuildContext context) => context.appBarInset + 8;

/// 底部导航占掉的高度：手机是悬浮底栏，平板是左侧侧栏（底部只剩手势条）。
double shellBottomInset(BuildContext context) {
  if (context.usesNavigationRail) {
    return MediaQuery.paddingOf(context).bottom;
  }
  if (context.isM3) {
    return m3NavigationInsetOf(context);
  }
  return NavigationDock.insetOf(context);
}

double pageBottomInset(BuildContext context) => shellBottomInset(context) + 24;

/// 遵循 SurfaceLevel 递增规则的超椭圆卡片（Prism）或稳重 12dp `surfaceContainerLow` 卡片（M3）。
class FrostedCard extends StatelessWidget {
  const FrostedCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onPressed,
    this.onLongPress,
    this.fill,
    this.radius = AppCorner.lg,
    this.pressScale = 0.985,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final Color? fill;
  final double radius;
  final double pressScale;

  @override
  Widget build(BuildContext context) {
    final isM3 = context.isM3;
    final scheme = context.colorScheme;
    final nextLevel = context.surfaceLevel.next;
    final bg = fill ?? nextLevel.colorOf(scheme, m3: isM3);
    final effectiveRadius = isM3 && radius == AppCorner.lg
        ? M3Corner.md
        : radius;
    final side = isM3 ? m3ReadingBorderSide(context, fill: bg) : BorderSide.none;
    final padded = SurfaceScope(
      level: nextLevel,
      child: Padding(padding: padding, child: child),
    );
    final inner = RepaintBoundary(
      child: onPressed != null || onLongPress != null
          ? FrostedTapSurface(
              fill: bg,
              radius: effectiveRadius,
              onPressed: onPressed,
              onLongPress: onLongPress,
              child: side == BorderSide.none
                  ? padded
                  : DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: styleShape(context, effectiveRadius, side: side),
                      ),
                      child: padded,
                    ),
            )
          : Container(
              decoration: ShapeDecoration(
                color: bg,
                shape: styleShape(context, effectiveRadius, side: side),
              ),
              child: padded,
            ),
    );
    // 信息流克制易读：M3 模式下不做卡片整体弹性缩放。
    if (isM3 || (onPressed == null && onLongPress == null)) return inner;
    return PressScale(scale: pressScale, child: inner);
  }
}

class FrostedTag extends StatelessWidget {
  const FrostedTag({
    super.key,
    required this.label,
    this.color,
    this.backgroundColor,
    this.icon,
  });

  final String label;
  final Color? color;
  final Color? backgroundColor;

  /// 标签末尾的小图标，例如签到完成后那个对勾。
  final Glyph? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final fg = color ?? scheme.primary;
    final bg = backgroundColor ?? fg.withValues(alpha: 0.12);
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyle.caption2
          .of(context)
          .copyWith(color: fg, fontWeight: FontWeight.w600),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: ShapeDecoration(
        color: bg,
        shape: AppShape.all(context.corner(AppCorner.xs)),
      ),
      child: icon == null
          ? text
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 被放进 Flexible 压缩时要能收缩，否则带图标的标签会顶出边界。
                Flexible(child: text),
                const SizedBox(width: 2),
                GlyphIcon(icon!, size: 10, color: fg),
              ],
            ),
    );
  }
}

class FrostedEmpty extends StatelessWidget {
  const FrostedEmpty({
    super.key,
    required this.title,
    this.message,
    this.icon = FrostedGlyphs.home,
    this.action,
  });

  final String title;
  final String? message;
  final Glyph icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlyphIcon(
              icon,
              size: 40,
              color: context.colorScheme.onSurfaceVariant.withValues(
                alpha: 0.5,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTextStyle.headline
                  .of(context)
                  .copyWith(
                    color: context.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            if (message != null && message!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

class FrostedLoading extends StatelessWidget {
  const FrostedLoading({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (context.isM3)
            const ExpressiveLoadingIndicator(size: 36)
          else
            const ActivityIndicator(size: 24),
          if (label != null) ...[
            const SizedBox(height: 10),
            Text(
              label!,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

class FrostedSectionTitle extends StatelessWidget {
  const FrostedSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
      child: Text(
        text,
        style: AppTextStyle.footnote
            .of(context)
            .copyWith(
              color: context.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class FrostedSettingsGroup extends StatelessWidget {
  const FrostedSettingsGroup({super.key, required this.children, this.fill});

  final List<Widget> children;

  /// 分组卡片的底色；不传时跟平台层级走（不透明）。带 alpha 时即为「微透玻璃」。
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final isM3 = context.isM3;
    final scheme = context.colorScheme;
    if (isM3) {
      final rowFill = fill ?? scheme.surfaceContainer;
      final side = m3ReadingBorderSide(context, fill: rowFill);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 2),
              _M3SegmentedRow(
                index: i,
                count: children.length,
                fill: rowFill,
                side: side,
                child: children[i],
              ),
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: FrostedCard(
        padding: EdgeInsets.zero,
        fill: fill,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              children[i],
              if (i < children.length - 1)
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Container(
                    height: 0.5,
                    color: context.colorScheme.outlineVariant.withValues(
                      alpha: 0.5,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// M3 Expressive 分段圆角列表行：外 16dp / 内 4dp，按压时内角弹性形变至 12dp。
class _M3SegmentedRow extends StatefulWidget {
  const _M3SegmentedRow({
    required this.index,
    required this.count,
    required this.fill,
    required this.side,
    required this.child,
  });

  final int index;
  final int count;
  final Color fill;
  final BorderSide side;
  final Widget child;

  @override
  State<_M3SegmentedRow> createState() => _M3SegmentedRowState();
}

class _M3SegmentedRowState extends State<_M3SegmentedRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final shape = m3SegmentedRowShape(
      context,
      index: widget.index,
      count: widget.count,
      pressed: _pressed,
    ).copyWith(side: widget.side);
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: context.motionDuration(M3Motion.fastSpatialDuration),
        curve: M3Motion.springCurve(
          M3Motion.fastSpatial,
          M3Motion.fastSpatialDuration,
        ),
        decoration: ShapeDecoration(color: widget.fill, shape: shape),
        clipBehavior: Clip.antiAlias,
        child: widget.child,
      ),
    );
  }
}
