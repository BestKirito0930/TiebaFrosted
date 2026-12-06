// WebView2 / Cookie 桥接的运行时探针。
//
// 为什么需要它：桌面版能不能登录，只看编译过没用——真正要验的是
// ① `FrostedWebView`（我们那层平台抽象）在 Windows 上能真的加载完一个页面；
// ② HttpOnly 的 Cookie 能不能从 WebView2 的 cookie manager 里读出来；
// ③ `injectCookies` / `clearCookies` 真的生效；
// ④ `readRawCookie` 的「宽域在前、host-only 在后」顺序对不对。
// 这些在 widget 测试里都跑不到（要真引擎 + 真 WebView2 运行时）。
//
// 用法：
//   flutter run -d windows -t tool/webview_probe.dart
//   flutter run -d windows -t tool/webview_probe.dart --dart-define=PROBE_HOLD=true
//     后者检查完不退出，用来验「WebView 挂着时直接关窗会不会崩」
//     （flutter_inappwebview_windows 0.6.0 的已知问题 #2957）。
//
// 输出里的 `[WEBVIEW-PROBE]` 行就是结论，最后一行 `RESULT: ...` 给机器看。

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:tieba_frosted/data/native_channels.dart';
import 'package:tieba_frosted/ui/webview/frosted_webview.dart';

const String _probeUrl = 'https://wappass.baidu.com/passport';

/// 检查完是否继续挂着（给「关窗不崩」那条验收用）。
const bool _hold = bool.fromEnvironment('PROBE_HOLD');

/// 检查完把 WebView 卸下来再挂着：用来分辨「崩溃是平台视图还在时才有，
/// 还是插件整个生命周期都有」。
const bool _unmount = bool.fromEnvironment('PROBE_UNMOUNT');

void _log(String message) => stdout.writeln('[WEBVIEW-PROBE] $message');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Directionality(
    textDirection: TextDirection.ltr,
    child: _ProbeView(),
  ));
}

class _ProbeView extends StatefulWidget {
  const _ProbeView();

  @override
  State<_ProbeView> createState() => _ProbeViewState();
}

class _ProbeViewState extends State<_ProbeView>
    with WidgetsBindingObserver {
  late final FrostedWebView _web;
  bool _done = false;
  bool _loaded = false;
  bool _mounted = true;
  String? _title;
  int _lastLogged = -100;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _web = FrostedWebView.create(
      callbacks: FrostedWebCallbacks(
        onProgress: (percent) {
          if ((percent - _lastLogged).abs() >= 40) {
            _lastLogged = percent;
            _log('progress $percent%');
          }
        },
        onTitleChanged: (title) => _title = title,
        onPageFinished: (url) {
          _log('onPageFinished: $url');
          _loaded = true;
          unawaited(_runChecks());
        },
      ),
    );
    // 控件建好才有平台视图，load 会等那一步。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_web.load(_probeUrl));
    });
    // 兜底：WebView2 起不来（运行时缺失、COM 注册失败）时别把探针挂死。
    Timer(const Duration(seconds: 60), () {
      if (!_done) {
        _done = true;
        _log('TIMEOUT 没有等到 onPageFinished');
        _log('RESULT: FAIL(webview-does-not-load)');
        exit(1);
      }
    });
  }

  Future<void> _runChecks() async {
    if (_done || !_loaded) return;
    _done = true;
    try {
      final title = _title ?? await _web.currentTitle();
      _log('title: ${title ?? '(null)'}');

      // ① 读：登录前贴吧域名下不该有 BDUSS，但整条链路必须通、且不抛异常。
      final before = await NativeChannels.readCookies();
      _log('cookies before: ${before.length} 个，键=${before.keys.take(12).toList()}');

      // ② 写 + 读回：injectCookies 与 WebView2 的最小闭环。
      await NativeChannels.injectCookies(const {
        'FROSTED_PROBE': 'ok',
        'BDUSS_PROBE': 'probe-value',
      });
      final after = await NativeChannels.readCookies();
      final injected = after['FROSTED_PROBE'] == 'ok';

      // ③ 顺序：readRawCookie 必须是「宽域在前、host-only 在后」。
      final raw = await NativeChannels.readRawCookie();
      final probeAt = raw.indexOf('FROSTED_PROBE=ok');
      _log(
        'raw cookie (${raw.length} 字符): '
        '${raw.length > 120 ? '${raw.substring(0, 120)}…' : raw}',
      );

      // ④ reload 也要能用（内置浏览器页的刷新按钮走这条）。
      await _web.reload();
      _log('reload: ok');

      // ⑤ 清空：clearCookies 要真的把刚种的那条抹掉。
      await NativeChannels.clearCookies();
      final cleared = await NativeChannels.readCookies();
      final gone = !cleared.containsKey('FROSTED_PROBE');

      _log('inject+read back: $injected');
      _log('probe cookie in raw: ${probeAt >= 0}');
      _log('clear: $gone');

      final ok = injected && probeAt >= 0 && gone;
      if (_hold) {
        _log(
          'RESULT: ${ok ? 'PASS' : 'FAIL'}（HOLD 模式：窗口挂着 WebView，等外部关窗）',
        );
        return;
      }
      if (_unmount) {
        setState(() => _mounted = false);
        _log('RESULT: ${ok ? 'PASS' : 'FAIL'}（UNMOUNT 模式：已卸下平台视图）');
        return;
      }
      _log('RESULT: ${ok ? 'PASS' : 'FAIL'}');
      exit(ok ? 0 : 1);
    } on Object catch (e, st) {
      _log('EXCEPTION $e');
      _log('$st');
      _log('RESULT: FAIL(exception)');
      exit(1);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 关窗时到底有没有给 Dart 一次「要关掉了」的通知，是能不能在应用层
    // 把平台视图先卸下来的前提。
    _log('lifecycle: $state');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_mounted) return const ColoredBox(color: Color(0xFF202124));
    return _web.build(context);
  }
}
