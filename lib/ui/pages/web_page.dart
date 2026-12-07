import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/links.dart';
import '../../data/native_channels.dart';
import '../../data/settings.dart';
import '../routes.dart';
import '../webview/frosted_webview.dart';
import '../widgets/common.dart';
import '../widgets/glyphs.dart';

/// 决定内置浏览器对一次导航请求的处置策略（纯函数，便于单测）。
enum WebNavAction {
  /// 允许 WebView 正常加载。
  allow,

  /// 拦截并丢弃（如 `file://`、`content://` 等本地敏感协议）。
  blockSilently,

  /// 贴吧自定义协议（`tieba://` / `com.baidu.tieba://`），回到 App 内部路由。
  openInTiebaApp,

  /// 第三方 App 自定义协议（如 `bdnetdisk://`、`intent://`、`mailto:`），
  /// 拦截以免覆盖当前网页，同时交由系统尝试拉起对应 App。
  openExternalScheme,

  /// 站外 `http(s)` 且用户关闭了内置浏览器设置，交由系统浏览器打开。
  openExternalBrowser,
}

WebNavAction decideWebNavigation({
  required String url,
  required bool isMainFrame,
  required bool useWebView,
}) {
  if (isBlockedLocalScheme(url)) {
    return WebNavAction.blockSilently;
  }
  if (isExternalAppScheme(url)) {
    final parsed = parseTiebaLink(url);
    if (parsed is! TiebaWebLink) {
      return WebNavAction.openInTiebaApp;
    }
    return WebNavAction.openExternalScheme;
  }
  if (!isMainFrame) {
    return WebNavAction.allow;
  }
  if (!useWebView) {
    final scheme = urlSchemeOf(url);
    if ((scheme == 'http' || scheme == 'https') &&
        parseTiebaLink(url) is TiebaWebLink) {
      return WebNavAction.openExternalBrowser;
    }
  }
  return WebNavAction.allow;
}

/// 内置浏览器页（支持刷新、复制当前链接、系统浏览器打开）。
///
/// 页面里的链接分三种去处：贴吧自己的链接留在本页或回到应用内；站外 `http(s)` 按
/// 「使用内置浏览器」设置决定留在本页还是交给系统浏览器；非 `http(s)` 的外部 App 协议
/// （如百度网盘 `bdnetdisk://`、`intent://`、`mailto:` 等）无论主框架还是子框架一律
/// 拦截并交由系统拉起对应应用，同时保留当前手机网页不被 `ERR_UNKNOWN_URL_SCHEME` 覆盖。
class WebPage extends StatefulWidget {
  const WebPage({
    super.key,
    required this.url,
    this.initialTitle,
  });

  final String url;
  final String? initialTitle;

  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage> {
  static const _schemeDebounce = Duration(milliseconds: 1200);

  late final FrostedWebView _controller;
  late String _currentUrl = widget.url;
  late String _title = widget.initialTitle ?? '网页';
  int _progress = 0;

  /// 记录用户是否已主动点击过页面：首次加载时网页 JS 自动探测唤端（如网盘自动
  /// 发 `bdnetdisk://`）若本机未装对应 App 则静默留在手机网页，不弹干扰提示；
  /// 用户主动点击「在 App 中打开」却未安装时才给出明确提示。
  bool _userInteracted = false;
  String? _lastSchemeUrl;
  DateTime? _lastSchemeAt;

  @override
  void initState() {
    super.initState();
    _controller = FrostedWebView.create(
      callbacks: FrostedWebCallbacks(
        onProgress: (percent) {
          if (mounted) setState(() => _progress = percent);
        },
        onUrlChanged: (url) {
          final scheme = urlSchemeOf(url);
          if (scheme == 'http' || scheme == 'https') {
            _currentUrl = url;
          }
        },
        onTitleChanged: (title) {
          if (mounted) setState(() => _title = title);
        },
        onPageFinished: (url) async {
          final scheme = urlSchemeOf(url);
          if (scheme == 'http' || scheme == 'https') {
            _currentUrl = url;
          }
          final title = await _controller.currentTitle();
          if (mounted && title != null && title.trim().isNotEmpty) {
            setState(() => _title = title.trim());
          }
        },
        interceptNavigation: _interceptNavigation,
      ),
    );
    unawaited(_controller.load(widget.url));
  }

  bool _interceptNavigation(String url, bool isMainFrame) {
    final action = decideWebNavigation(
      url: url,
      isMainFrame: isMainFrame,
      useWebView: context.read<FrostedSettings>().useWebView,
    );
    switch (action) {
      case WebNavAction.allow:
        return false;
      case WebNavAction.blockSilently:
        return true;
      case WebNavAction.openInTiebaApp:
        unawaited(openTiebaUrl(context, url));
        return true;
      case WebNavAction.openExternalScheme:
        unawaited(_handOffAppScheme(url));
        return true;
      case WebNavAction.openExternalBrowser:
        // 拦下来之后顺手交给系统浏览器，否则这次点击会石沉大海。
        unawaited(_handOffBrowser(url));
        return true;
    }
  }

  Future<void> _handOffAppScheme(String url) async {
    final now = DateTime.now();
    if (_lastSchemeUrl == url &&
        _lastSchemeAt != null &&
        now.difference(_lastSchemeAt!) < _schemeDebounce) {
      return;
    }
    _lastSchemeUrl = url;
    _lastSchemeAt = now;

    final userTriggered = _userInteracted;
    final ok = await NativeChannels.openInBrowser(url);
    if (ok || !mounted) return;

    final fallback = extractIntentFallbackUrl(url);
    if (fallback != null && fallback != _currentUrl) {
      unawaited(_controller.load(fallback));
      return;
    }
    if (userTriggered) {
      showFrostedToast(context, '未安装可打开此链接的应用');
    }
  }

  Future<void> _handOffBrowser(String url) async {
    final ok = await NativeChannels.openInBrowser(url);
    if (!ok && mounted) {
      showFrostedToast(context, '没有找到可用的系统浏览器');
    }
  }

  @override
  Widget build(BuildContext context) {
    return FrostedPage(
      title: _title,
      actions: [
        IconButton(
          onPressed: () => _controller.reload(),
          tooltip: '刷新',
          icon: const GlyphIcon(FrostedGlyphs.refresh, size: 19),
        ),
        IconButton(
          onPressed: () => _handOffBrowser(_currentUrl),
          tooltip: '用浏览器打开',
          icon: const GlyphIcon(FrostedGlyphs.openExternal, size: 19),
        ),
        IconButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: _currentUrl));
            if (context.mounted) showFrostedToast(context, '已复制链接');
          },
          tooltip: '复制链接',
          icon: const GlyphIcon(FrostedGlyphs.link, size: 19),
        ),
      ],
      body: Padding(
        padding: EdgeInsets.only(top: pageTopInset(context)),
        child: Column(
          children: [
            if (_progress > 0 && _progress < 100)
              LinearProgressIndicator(value: _progress / 100.0),
            Expanded(
              child: Listener(
                onPointerDown: (_) => _userInteracted = true,
                child: _controller.build(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
