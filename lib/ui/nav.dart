import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart' hide PredictiveBackHost;

import '../core/platform.dart';
import 'predictive_back.dart';

/// 侧滑返回在这台设备上默认是否开启。
///
/// 桌面默认关：鼠标左键横拖（比如拖选文字、拖着看长图）会被当成返回手势，
/// 一不小心就把页面划走了，返回交给左上角箭头 / 工具栏后退。
bool get _dragBackByDefault => !frostedIsDesktop;

Future<T?> pushPage<T>(
  BuildContext context,
  Widget page, {
  bool? dragBack,
  bool capped = true,
}) {
  final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  final isM3 = context.isM3;
  Widget wrapPage(BuildContext routeContext) {
    final host = PredictiveBackHost(child: page);
    if (!capped) return host;
    final bg = Theme.of(routeContext).scaffoldBackgroundColor;
    return ContentColumn(
      backgroundColor: bg.a < 1.0 ? const Color(0x00000000) : bg,
      child: host,
    );
  }
  if (isM3) {
    return Navigator.of(context).push<T>(
      SharedAxisPageRoute<T>(
        builder: wrapPage,
        dragBackEnabled: dragBack ?? _dragBackByDefault,
        reduceMotion: reduceMotion,
      ),
    );
  }
  return Navigator.of(context).push<T>(
    _FrostedCardPageRoute<T>(
      builder: wrapPage,
      dragBackEnabled: dragBack ?? _dragBackByDefault,
      reduceMotion: reduceMotion,
    ),
  );
}

/// 详情类页面：宽屏进右栏，窄屏与改造前一样整页推入。
///
/// 已经在右栏里时一律推入右栏自己的 Navigator，这样「帖子 → 楼中楼 → 用户主页」
/// 的下钻留在右半边，不会盖住左边的列表。
///
/// [selection] 给列表用来标记当前选中的是哪一项。
Future<T?> openDetail<T>(
  BuildContext context,
  Widget page, {
  Object? selection,
  bool? dragBack,
}) {
  final resolved = dragBack ?? _dragBackByDefault;
  final pane = DetailPaneScope.maybeOf(context);
  if (pane == null) {
    return pushPage<T>(context, page, dragBack: resolved);
  }
  if (pane.owns(context)) {
    return Navigator.of(context).push<T>(
      context.isM3
          ? SharedAxisPageRoute<T>(
              builder: (_) => page,
              dragBackEnabled: resolved,
              reduceMotion:
                  MediaQuery.maybeDisableAnimationsOf(context) ?? false,
            )
          : CardPageRoute<T>(
              builder: (_) => page,
              dragBackEnabled: resolved,
              reduceMotion:
                  MediaQuery.maybeDisableAnimationsOf(context) ?? false,
            ),
    );
  }
  if (context.canShowTwoPane) {
    pane.show((_) => page, selection: selection);
    return Future<T?>.value();
  }
  return pushPage<T>(context, page, dragBack: resolved);
}

/// 轻量半透明看图路由：淡入 + 轻缩放，配合看图器下拉跟手关闭实时透出底层页面。
Future<T?> pushLightboxPage<T>(BuildContext context, Widget page) {
  final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return Navigator.of(context).push<T>(
    _FrostedLightboxRoute<T>(
      opaque: false,
      barrierColor: null,
      transitionDuration: disableAnim
          ? Duration.zero
          : const Duration(milliseconds: 220),
      reverseTransitionDuration: disableAnim
          ? Duration.zero
          : const Duration(milliseconds: 190),
      pageBuilder: (_, _, _) => PredictiveBackHost(child: page),
      transitionsBuilder: (context, animation, _, child) {
        if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
          return child;
        }
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        final scale = Tween<double>(begin: 0.94, end: 1.0).animate(curved);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(scale: scale, child: child),
        );
      },
    ),
  );
}

Future<T?> openDialog<T>(BuildContext context, Widget child) =>
    showFloatingDialog<T>(context: context, child: child);

/// 覆写预测性返回的提交 / 取消收尾：
///
/// Flutter 默认的 [TransitionRoute.handleCommitBackGesture] 会在 `navigator.pop()`
/// 后强行调用 `controller.reverse(from: 1.0)`，既把已滑出的卡片跳回起点，又把
/// [CardRouteMixin.didPop] 的 300ms 弹簧替换成 ~550ms 线性匀速退场；
/// 取消手势时的 `controller.forward()` 同样走线性长时长。这里直接沿用
/// [CardRouteMixin.settleTo] 的弹簧从当前进度收尾。
class _FrostedCardPageRoute<T> extends CardPageRoute<T> {
  _FrostedCardPageRoute({
    required super.builder,
    super.dragBackEnabled,
    super.reduceMotion,
  });

  @override
  void handleCommitBackGesture() {
    if (isCurrent) {
      navigator?.pop();
    }
    navigator?.didStopUserGesture();
  }

  @override
  void handleCancelBackGesture() {
    final ctrl = controller;
    if (isCurrent && ctrl != null && !ctrl.isCompleted) {
      settleTo(1);
    }
    navigator?.didStopUserGesture();
  }
}

/// 看图器路由的预测性返回提交：直接从当前进度 pop 淡出，避免默认实现
/// `reverse(from: 1.0)` 造成画面先闪回不透明再退出。
class _FrostedLightboxRoute<T> extends PageRouteBuilder<T> {
  _FrostedLightboxRoute({
    required super.pageBuilder,
    required super.transitionsBuilder,
    super.transitionDuration,
    super.reverseTransitionDuration,
    super.opaque,
    super.barrierColor,
  });

  @override
  void handleCommitBackGesture() {
    if (isCurrent) {
      navigator?.pop();
    }
    navigator?.didStopUserGesture();
  }
}
