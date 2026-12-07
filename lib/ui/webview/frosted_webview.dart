import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart' as iaw;
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/links.dart';
import '../../core/platform.dart';

/// WebView 回调集合（两个实现共用一套语义）。
class FrostedWebCallbacks {
  const FrostedWebCallbacks({
    this.onProgress,
    this.onPageFinished,
    this.onUrlChanged,
    this.onTitleChanged,
    this.interceptNavigation,
  });

  /// 0–100。
  final ValueChanged<int>? onProgress;

  /// 主框架加载完成（拿到的是当前 URL）。
  final ValueChanged<String>? onPageFinished;

  /// URL 变了（重定向、站内跳转）。
  final ValueChanged<String>? onUrlChanged;

  final ValueChanged<String>? onTitleChanged;

  /// 返回 true 表示拦下这次导航（含主框架跳转以及子框架里的自定义 App 协议拉起）。
  final bool Function(String url, bool isMainFrame)? interceptNavigation;
}

/// 平台无关的 WebView。
///
/// Android / iOS 走 `webview_flutter`（引擎自带的系统 WebView），Windows 走
/// `flutter_inappwebview` 的 WebView2 —— `webview_flutter` 没有 Windows 实现，
/// 而 `webview_windows` 既读不到 Cookie（BDUSS / STOKEN 是 HttpOnly，JS 也读不到）
/// 也没有导航拦截，登录链路走不通，所以只能选 inappwebview。
///
/// 用法：`create()` 之后先 `build(context)` 拿到控件、再 `load(url)`。桌面实现要等
/// 平台视图建好才有控制器，`load` / `reload` / `currentTitle` 内部会等那一步。
abstract class FrostedWebView {
  factory FrostedWebView.create({required FrostedWebCallbacks callbacks}) =>
      frostedIsDesktop
      ? _DesktopWebView(callbacks)
      : _MobileWebView(callbacks);

  Widget build(BuildContext context);

  Future<void> load(String url);

  Future<void> reload();

  Future<String?> currentTitle();
}

/// Android / iOS：`webview_flutter`。
class _MobileWebView implements FrostedWebView {
  _MobileWebView(this.callbacks) {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (percent) => callbacks.onProgress?.call(percent),
          onUrlChange: (change) {
            final url = change.url;
            if (url != null && url.isNotEmpty) callbacks.onUrlChanged?.call(url);
          },
          onPageFinished: (url) => callbacks.onPageFinished?.call(url),
          onNavigationRequest: (request) {
            // 非 http(s) 自定义 App 协议（如网盘通过隐藏 iframe 拉起 bdnetdisk://）
            // 即使发生在子框架也要交给拦截器，否则 WebView 会静默失败或覆盖整页。
            final shouldCheck =
                request.isMainFrame || !isWebViewNativeScheme(request.url);
            if (shouldCheck &&
                (callbacks.interceptNavigation?.call(
                      request.url,
                      request.isMainFrame,
                    ) ??
                    false)) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      );
  }

  final FrostedWebCallbacks callbacks;
  late final WebViewController _controller;

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);

  @override
  Future<void> load(String url) => _controller.loadRequest(Uri.parse(url));

  @override
  Future<void> reload() => _controller.reload();

  @override
  Future<String?> currentTitle() => _controller.getTitle();
}

/// Windows（以及将来的 Linux / macOS）：`flutter_inappwebview`。
class _DesktopWebView implements FrostedWebView {
  _DesktopWebView(this.callbacks);

  final FrostedWebCallbacks callbacks;

  /// 平台视图建好之前控制器是 null，所有操作都先等这里。
  final Completer<iaw.InAppWebViewController> _ready =
      Completer<iaw.InAppWebViewController>();

  /// 平台视图必须复用同一个 widget 实例：换实例会让 WebView2 整块重建
  /// （登录页正在输验证码时特别致命）。
  Widget? _view;

  @override
  Widget build(BuildContext context) {
    // 用户数据目录由 runner 里的 WEBVIEW2_USER_DATA_FOLDER 指定（见 main.cpp），
    // 这里用默认环境即可——刻意不自定义 WebViewEnvironment：那条路径会让插件的
    // 退出 teardown 变成 0xC0000005 硬崩（实施记录 §3.9）。
    return _view ??= iaw.InAppWebView(
      initialSettings: iaw.InAppWebViewSettings(
        javaScriptEnabled: true,
        // 贴吧登录页里的图片 / 视频不要求用户手势才会播。
        mediaPlaybackRequiresUserGesture: false,
        transparentBackground: true,
      ),
      onWebViewCreated: (controller) {
        if (!_ready.isCompleted) _ready.complete(controller);
      },
      onProgressChanged: (_, percent) => callbacks.onProgress?.call(percent),
      onLoadStop: (_, url) {
        if (url != null) callbacks.onPageFinished?.call(url.toString());
      },
      onUpdateVisitedHistory: (_, url, _) {
        if (url != null) callbacks.onUrlChanged?.call(url.toString());
      },
      onTitleChanged: (_, title) {
        if (title != null && title.trim().isNotEmpty) {
          callbacks.onTitleChanged?.call(title.trim());
        }
      },
      shouldOverrideUrlLoading: (_, action) async {
        final url = action.request.url?.toString() ?? '';
        if (url.isEmpty) return iaw.NavigationActionPolicy.ALLOW;
        final isMain = action.isForMainFrame;
        final shouldCheck = isMain || !isWebViewNativeScheme(url);
        if (shouldCheck &&
            (callbacks.interceptNavigation?.call(url, isMain) ?? false)) {
          return iaw.NavigationActionPolicy.CANCEL;
        }
        return iaw.NavigationActionPolicy.ALLOW;
      },
    );
  }

  @override
  Future<void> load(String url) async {
    final controller = await _ready.future;
    await controller.loadUrl(urlRequest: iaw.URLRequest(url: iaw.WebUri(url)));
  }

  @override
  Future<void> reload() async {
    final controller = await _ready.future;
    await controller.reload();
  }

  @override
  Future<String?> currentTitle() async {
    final controller = await _ready.future;
    return controller.getTitle();
  }
}
