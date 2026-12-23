import 'dart:async';
import 'dart:io' show Platform, Process;

import 'package:app_links/app_links.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart' as iaw;

import '../core/platform.dart';

/// Android 原生 MethodChannel 桥接（Cookie、相册、系统浏览器、分享）。
///
/// Windows 没有这些通道，能纯 Dart 做的就地做（外链、Cookie 走 WebView2），
/// 做不了的明确退化。
abstract final class NativeChannels {
  static const _cookies = MethodChannel('frosted/cookies');
  static const _media = MethodChannel('frosted/media');
  static const _browser = MethodChannel('frosted/browser');
  static const _share = MethodChannel('frosted/share');
  static const _official = MethodChannel('frosted/official');
  static const _scheduler = MethodChannel('frosted/scheduler');
  static const _screen = MethodChannel('frosted/screen');
  static const _deepLink = EventChannel('frosted/deeplink');

  /// 桌面读 Cookie 用的域名顺序，与 `MainActivity.cookieUrls` 一致。
  ///
  /// 合并时按**反序**遍历：贴吧域名的 Cookie 最后写入，同名以贴吧为准。
  /// passport / wappass 也会种 STOKEN，但那是网页登录凭证，贴吧写接口不认它。
  static const _desktopCookieUrls = <String>[
    'https://tieba.baidu.com',
    'https://c.tieba.baidu.com',
    'https://wappass.baidu.com',
    'https://passport.baidu.com',
  ];


  /// `frosted/deeplink` 只有 Android 侧实现（`MainActivity` 的 `onNewIntent` 往
  /// sink 里投）。iOS 与 Windows / Linux / macOS 都没有这个通道，而
  /// `EventChannel.receiveBroadcastStream()` 在 listen 阶段抛的
  /// `MissingPluginException` 会被框架直接报成未处理异常（`handleError` 接不到），
  /// 所以这里按能力短路，别去听一个不存在的通道。
  static bool get hasNativeDeepLinkChannel => Platform.isAndroid;

  /// Windows / Linux / macOS：下面这些通道一个都不存在（Android 的 Kotlin 实现
  /// 专属），能纯 Dart 做的就地做掉，做不了的明确退化。
  ///
  /// 用 `frostedIsDesktop`（`defaultTargetPlatform` 口径）而不是 `Platform.isWindows`：
  /// widget 测试跑在 Windows 机器上时，前者是 android、后者是 true，用后者会让
  /// Cookie 读取在测试里走 WebView2 分支，把 mock 掉的通道绕过去。
  static bool get isDesktop => frostedIsDesktop;

  static Future<Map<String, String>> readCookies() async {
    if (isDesktop) return _desktopReadCookies();
    try {
      final raw = await _cookies.invokeMapMethod<String, dynamic>('read');
      if (raw == null) return const {};
      return {
        for (final entry in raw.entries)
          if (entry.value != null && entry.value.toString().isNotEmpty)
            entry.key: entry.value.toString(),
      };
    } on MissingPluginException {
      return const {};
    } on PlatformException {
      return const {};
    }
  }

  static Future<String> readRawCookie({
    String url = 'https://tieba.baidu.com',
  }) async {
    if (isDesktop) return _desktopRawCookie(url);
    try {
      return await _cookies.invokeMethod<String>('readRaw', {'url': url}) ?? '';
    } on MissingPluginException {
      return '';
    } on PlatformException {
      return '';
    }
  }

  /// 只取贴吧域名下的 Cookie（等价于 TiebaLite 的
  /// `CookieManager.getCookie("https://tieba.baidu.com")`）。
  ///
  /// 贴吧写接口认的是贴吧域名的 `STOKEN`；passport / wappass 域名下也种了同名
  /// Cookie，那是网页登录凭证，混进来就会拿到错的那一份——表现为帖子能看、
  /// 收藏和回帖全被服务端判成未登录。
  static Future<Map<String, String>> readTiebaCookies() async {
    final raw = await readRawCookie(url: 'https://tieba.baidu.com');
    if (raw.isEmpty) return const {};
    final map = <String, String>{};
    for (final part in raw.split(';')) {
      final trimmed = part.trim();
      final idx = trimmed.indexOf('=');
      if (idx <= 0) continue;
      final key = trimmed.substring(0, idx).trim();
      final value = trimmed.substring(idx + 1).trim();
      if (key.isNotEmpty && value.isNotEmpty) map[key] = value;
    }
    return map;
  }

  static Future<void> injectCookies(Map<String, String> cookies) async {
    if (isDesktop) {
      await _desktopInjectCookies(cookies);
      return;
    }
    try {
      await _cookies.invokeMethod<void>('inject', {'cookies': cookies});
    } on MissingPluginException {
      // 非 Android 环境静默忽略
    } on PlatformException {
      // 忽略
    }
  }

  static Future<void> clearCookies() async {
    if (isDesktop) {
      try {
        await iaw.CookieManager.instance().deleteAllCookies();
      } on Object {
        // 拿不到 WebView2 的环境时清不掉，登录页还有粘贴 Cookie 那条路
      }
      return;
    }
    try {
      await _cookies.invokeMethod<void>('clear');
    } on MissingPluginException {
      // 忽略
    } on PlatformException {
      // 忽略
    }
  }

  // ---- 桌面（WebView2 / flutter_inappwebview）的 Cookie 实现 ----
  //
  // BDUSS / STOKEN 都是 HttpOnly，`document.cookie` 读不到，必须走原生
  // CookieManager；这也正是 `webview_windows` 用不了的原因（它只有 clearCookies）。
  //
  // 用默认的 WebView2 环境（用户数据目录由 runner 里的 WEBVIEW2_USER_DATA_FOLDER
  // 指定，见 main.cpp）：WebView 和 CookieManager 都走默认环境，天然是同一套 cookie。

  static Future<List<iaw.Cookie>> _desktopCookieList(String url) async {
    try {
      return await iaw.CookieManager.instance().getCookies(
        url: iaw.WebUri(url),
      );
    } on Object {
      // 单个域读失败不影响其它域；真全读不到时上层会提示「请先在网页完成登录」
      return const [];
    }
  }

  static Future<Map<String, String>> _desktopReadCookies() async {
    final merged = <String, String>{};
    for (final url in _desktopCookieUrls.reversed) {
      for (final cookie in await _desktopCookieList(url)) {
        if (cookie.name.isEmpty || cookie.value.isEmpty) continue;
        merged[cookie.name] = cookie.value;
      }
    }
    return merged;
  }

  /// 拼成 `k=v; k2=v2`，顺序必须**宽域在前、host-only 在后**。
  ///
  /// 反过来的话 host-only 的同名 Cookie 会被宽域的覆盖，v1.1.4 那个「能看帖、
  /// 回帖收藏说未登录」的 bug 会在桌面上原样复发。
  static Future<String> _desktopRawCookie(String url) async {
    final host = Uri.tryParse(url)?.host ?? 'tieba.baidu.com';
    final wide = <iaw.Cookie>[];
    final hostOnly = <iaw.Cookie>[];
    for (final cookie in await _desktopCookieList(url)) {
      if (cookie.name.isEmpty || cookie.value.isEmpty) continue;
      final domain = (cookie.domain ?? '').replaceFirst(RegExp(r'^\.'), '');
      if (domain == host) {
        hostOnly.add(cookie);
      } else {
        wide.add(cookie);
      }
    }
    return [...wide, ...hostOnly]
        .map((cookie) => '${cookie.name}=${cookie.value}')
        .join('; ');
  }

  static Future<void> _desktopInjectCookies(Map<String, String> cookies) async {
    final manager = iaw.CookieManager.instance();
    final expires = DateTime.now()
        .add(const Duration(days: 30))
        .millisecondsSinceEpoch;
    for (final entry in cookies.entries) {
      if (entry.key.isEmpty || entry.value.isEmpty) continue;
      // 与 `MainActivity.plantCookies` 一样种两份：宽域一份、贴吧域一份。
      for (final domain in const ['.baidu.com', '.tieba.baidu.com']) {
        try {
          await manager.setCookie(
            url: iaw.WebUri('https://tieba.baidu.com'),
            name: entry.key,
            value: entry.value,
            path: '/',
            domain: domain,
            expiresDate: expires,
            isSecure: true,
          );
        } on Object {
          // 忽略单条失败：整份 Cookie 里通常还有别的能用
        }
      }
    }
  }

  static Future<String> saveImage(Uint8List bytes, {required String name}) async {
    final uri = await _media.invokeMethod<String>('saveImage', {
      'bytes': bytes,
      'name': name,
    });
    if (uri == null || uri.isEmpty) {
      throw StateError('保存图片失败');
    }
    return uri;
  }

  static Future<String> saveVideo(
    String path, {
    required String name,
    String mime = 'video/mp4',
  }) async {
    final uri = await _media.invokeMethod<String>('saveVideo', {
      'path': path,
      'name': name,
      'mime': mime,
    });
    if (uri == null || uri.isEmpty) {
      throw StateError('保存视频失败');
    }
    return uri;
  }

  static Future<bool> openInBrowser(String url) async {
    if (isDesktop) {
      // 桌面没有 ACTION_VIEW：Windows 交给 explorer 的默认处理程序（http/https
      // 会走默认浏览器），macOS / Linux 用系统自带的 open / xdg-open。
      try {
        if (Platform.isWindows) {
          await Process.run('explorer.exe', [url]);
          return true;
        }
        final opener = Platform.isMacOS ? 'open' : 'xdg-open';
        final result = await Process.run(opener, [url]);
        return result.exitCode == 0;
      } on Object {
        return false;
      }
    }
    try {
      return await _browser.invokeMethod<bool>('open', {'url': url}) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<String?> consumeInitialDeepLink() async {
    if (isDesktop) {
      // Windows 上 app_links 从命令行拿初始链接（要求「exe + 一条链接」），
      // MSIX 打包时则由清单里的协议激活投递。
      try {
        final uri = await AppLinks().getInitialLink();
        return uri?.toString();
      } on Object {
        return null;
      }
    }
    if (!hasNativeDeepLinkChannel) return null;
    try {
      return await _browser.invokeMethod<String>('initialLink');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 热启动时 onNewIntent 送来的链接流（app 已在前台又收到 VIEW intent）。
  ///
  /// 桌面换成 app_links 的 `uriLinkStream`（新实例由 runner 的
  /// `SendAppLinkToInstance()` 转发进来）；Android 仍走 EventChannel。
  static Stream<String> deepLinks() {
    if (isDesktop) {
      return AppLinks().uriLinkStream
          .map((uri) => uri.toString())
          .where((link) => link.isNotEmpty)
          .handleError((Object _) {});
    }
    if (!hasNativeDeepLinkChannel) return const Stream<String>.empty();
    return _deepLink
        .receiveBroadcastStream()
        .map((event) => event?.toString() ?? '')
        .where((link) => link.isNotEmpty)
        .handleError((Object _) {});
  }

  static Future<bool> shareText(String text, {String? subject}) async {
    try {
      return await _share.invokeMethod<bool>('shareText', {
            'text': text,
            'subject': subject,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> shareImage(
    Uint8List bytes, {
    required String name,
  }) async {
    final ok = await _share.invokeMethod<bool>('shareImage', {
      'bytes': bytes,
      'name': name,
    });
    return ok ?? false;
  }

  /// 设备上是否装了官方贴吧（`com.baidu.tieba` / `com.baidu.tieba_mini`）。
  static Future<bool> hasOfficialTieba() async {
    try {
      return await _official.invokeMethod<bool>('installed') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 把贴吧 deep link 交给官方客户端；[uri] 为空时只是把官方 App 打开。
  static Future<bool> openOfficialTieba(String uri) async {
    try {
      return await _official.invokeMethod<bool>('open', {'uri': uri}) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 播放视频时防止自动息屏（Android `FLAG_KEEP_SCREEN_ON`，iOS `isIdleTimerDisabled`）。
  ///
  /// 桌面没有这个通道：Windows 由系统电源策略决定，不在这里强行接管。
  static Future<void> setKeepScreenOn(bool enabled) async {
    if (isDesktop) return;
    try {
      await _screen.invokeMethod<void>('setKeepScreenOn', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // 非 Android / iOS 环境（或测试）没有实现，忽略
    } on PlatformException {
      // 忽略
    }
  }

  /// 同步 Android 原生每日定时签到闹钟计划（重启设备后自动恢复）。
  static Future<bool> syncAutoSignSchedule({
    required bool enabled,
    required int hour,
    required int minute,
  }) async {
    try {
      return await _scheduler.invokeMethod<bool>('syncAutoSign', {
            'enabled': enabled,
            'hour': hour,
            'minute': minute,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// 同步 Android 原生后台周期通知检查（`intervalMinutes <= 0` 时取消）。
  static Future<bool> syncNoticeCheckSchedule({
    required int intervalMinutes,
  }) async {
    try {
      return await _scheduler.invokeMethod<bool>('syncNoticeCheck', {
            'intervalMinutes': intervalMinutes,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
