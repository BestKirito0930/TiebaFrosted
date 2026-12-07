/// 贴吧链接解析结果（帖子 / 贴吧 / 用户 / 楼中楼 / 外链）。
sealed class TiebaLink {
  const TiebaLink();
}

final class TiebaThreadLink extends TiebaLink {
  const TiebaThreadLink({
    required this.threadId,
    this.postId,
    this.subPostId,
  });

  final int threadId;
  final int? postId;
  final int? subPostId;
}

final class TiebaForumLink extends TiebaLink {
  const TiebaForumLink(this.forumName);

  final String forumName;
}

final class TiebaUserLink extends TiebaLink {
  const TiebaUserLink({this.uid, this.portrait});

  final int? uid;
  final String? portrait;
}

final class TiebaWebLink extends TiebaLink {
  const TiebaWebLink(this.url);

  final String url;
}

/// 解析贴吧 URL 或自定义 scheme（`tieba://...` / `https://tieba.baidu.com/...`）。
TiebaLink parseTiebaLink(String raw) {
  final trimmed = raw.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return TiebaWebLink(trimmed);

  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  final path = uri.path;

  // 贴吧客户端自己的跳转协议：preview_file 带真实地址，其余是客户端专有能力。
  // 实际链接形如 `tiebaclient://action/preview_file?url=…`，动作在路径里。
  if (scheme == 'tiebaclient') {
    final action = uri.queryParameters['action'] ??
        (path.startsWith('/') ? path.substring(1) : path);
    if (action == 'preview_file') {
      final real = uri.queryParameters['url'];
      if (real != null && real.isNotEmpty) return parseTiebaLink(real);
    }
    return TiebaWebLink(trimmed);
  }

  // 贴吧网页「App内查看」按钮发的协议：`com.baidu.tieba://unidispatch/pb?tid=…`。
  // 官方客户端与贴吧 Lite 都靠它接住网页跳转，动作在路径里。
  if (scheme == 'com.baidu.tieba' && host == 'unidispatch') {
    final action = path.startsWith('/') ? path.substring(1) : path;
    final q = uri.queryParameters;
    switch (action) {
      case 'pb':
        final tid = int.tryParse(q['tid'] ?? '');
        if (tid != null && tid > 0) {
          return TiebaThreadLink(
            threadId: tid,
            postId: int.tryParse(q['pid'] ?? q['hightlight_anchor_pid'] ?? ''),
            subPostId: int.tryParse(q['spid'] ?? q['cid'] ?? ''),
          );
        }
      case 'frs':
        final kw = q['kw'] ?? q['forum_name'] ?? q['forumName'];
        if (kw != null && kw.isNotEmpty) return TiebaForumLink(kw);
      case 'user':
      case 'personal':
        final uid = int.tryParse(q['uid'] ?? '');
        if (uid != null && uid > 0) return TiebaUserLink(uid: uid);
        final portrait = q['portrait'] ?? q['id'];
        if (portrait != null && portrait.isNotEmpty) {
          return TiebaUserLink(portrait: portrait);
        }
    }
    return TiebaWebLink(trimmed);
  }

  // 贴吧的跳转中转页，真实地址在 url 参数里，偶尔会被拼成 http://https:// 或省略协议。
  if (path == '/mo/q/checkurl') {
    final real = uri.queryParameters['url']?.trim();
    if (real != null && real.isNotEmpty) {
      var normalized = real.replaceFirst('http://https://', 'https://');
      if (normalized.startsWith('//')) {
        normalized = 'https:$normalized';
      } else if (!normalized.contains('://') &&
          !normalized.contains(':') &&
          normalized.contains('.')) {
        normalized = 'https://$normalized';
      }
      return parseTiebaLink(normalized);
    }
  }

  if (scheme == 'tieba') {
    final tid = int.tryParse(uri.queryParameters['tid'] ?? uri.queryParameters['kz'] ?? '');
    if (tid != null && tid > 0) {
      return TiebaThreadLink(
        threadId: tid,
        postId: int.tryParse(uri.queryParameters['pid'] ?? ''),
        subPostId: int.tryParse(uri.queryParameters['spid'] ?? uri.queryParameters['cid'] ?? ''),
      );
    }
    final kw = uri.queryParameters['kw'] ?? uri.queryParameters['forum'];
    if (kw != null && kw.isNotEmpty) {
      return TiebaForumLink(kw);
    }
    final uid = int.tryParse(uri.queryParameters['uid'] ?? '');
    if (uid != null && uid > 0) return TiebaUserLink(uid: uid);
  }

  final isTiebaHost = host == 'tieba.baidu.com' ||
      host == 'tiebac.baidu.com' ||
      host == 'wapp.baidu.com' ||
      host.endsWith('.tieba.baidu.com');

  if (isTiebaHost) {
    // /p/1234567890
    final pMatch = RegExp(r'^/p/(\d+)').firstMatch(path);
    if (pMatch != null) {
      final tid = int.tryParse(pMatch.group(1)!);
      if (tid != null && tid > 0) {
        return TiebaThreadLink(
          threadId: tid,
          postId: int.tryParse(
            uri.queryParameters['pid'] ?? uri.queryParameters['fid_pid'] ?? '',
          ),
          subPostId: int.tryParse(
            uri.queryParameters['cid'] ?? uri.queryParameters['spid'] ?? '',
          ),
        );
      }
    }

    // /f?kz=123456 或 /mo/q/m?kz=123456
    final kz = int.tryParse(uri.queryParameters['kz'] ?? uri.queryParameters['tid'] ?? '');
    if (kz != null && kz > 0) {
      return TiebaThreadLink(
        threadId: kz,
        postId: int.tryParse(uri.queryParameters['pid'] ?? ''),
        subPostId: int.tryParse(uri.queryParameters['cid'] ?? ''),
      );
    }

    // /f?kw=贴吧名
    final kw = uri.queryParameters['kw'];
    if (kw != null && kw.isNotEmpty) {
      return TiebaForumLink(kw);
    }

    // /home/main?id=tb.1.xxx 或 ?un=xxx 或 ?uid=123
    if (path.startsWith('/home/main')) {
      final uid = int.tryParse(uri.queryParameters['uid'] ?? '');
      final id = uri.queryParameters['id'];
      if (uid != null && uid > 0) return TiebaUserLink(uid: uid);
      if (id != null && id.isNotEmpty) return TiebaUserLink(portrait: id);
    }
  }

  return TiebaWebLink(trimmed);
}

const Set<String> _webViewNativeSchemes = {
  '',
  'http',
  'https',
  'about',
  'data',
  'blob',
  'javascript',
};

const Set<String> _blockedLocalSchemes = {
  'file',
  'content',
  'chrome',
};

/// 提取 URL 的小写 scheme；解析失败或无 scheme 返回空串。
String urlSchemeOf(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  return Uri.tryParse(trimmed)?.scheme.toLowerCase() ?? '';
}

/// WebView 原生能够自己处理的协议（网页、空白页、数据 URL 等）。
bool isWebViewNativeScheme(String url) =>
    _webViewNativeSchemes.contains(urlSchemeOf(url));

/// 禁止交由外部应用或网页任意跳转的本地敏感协议。
bool isBlockedLocalScheme(String url) =>
    _blockedLocalSchemes.contains(urlSchemeOf(url));

/// 第三方 App 自定义协议或系统协议（如 `bdnetdisk://`、`intent://`、`mailto:`、`tel:`）。
///
/// Android WebView 无法直接渲染这类地址，不拦截会把当前网页覆盖成
/// `net::ERR_UNKNOWN_URL_SCHEME`；必须拦截并交由系统拉起对应应用。
bool isExternalAppScheme(String url) {
  final scheme = urlSchemeOf(url);
  if (scheme.isEmpty) return false;
  return !_webViewNativeSchemes.contains(scheme) &&
      !_blockedLocalSchemes.contains(scheme);
}

/// 从 Android `intent://...#Intent;...;S.browser_fallback_url=...;end` 中提取 http(s) 回退网页。
String? extractIntentFallbackUrl(String raw) {
  final trimmed = raw.trim();
  if (urlSchemeOf(trimmed) != 'intent') return null;
  final hashIdx = trimmed.indexOf('#Intent;');
  if (hashIdx < 0) return null;
  final fragment = trimmed.substring(hashIdx + '#Intent;'.length);
  for (final part in fragment.split(';')) {
    const key = 'S.browser_fallback_url=';
    if (!part.startsWith(key)) continue;
    final encoded = part.substring(key.length);
    if (encoded.isEmpty) return null;
    try {
      final decoded = Uri.decodeComponent(encoded).trim();
      final scheme = urlSchemeOf(decoded);
      if (scheme == 'http' || scheme == 'https') return decoded;
    } on Object {
      return null;
    }
  }
  return null;
}

/// 当直接收到 `bdnetdisk://` / `baidunetdisk://` 分享链接且本机未装网盘 App 时，
/// 还原对应的百度网盘手机网页地址，避免用户完全打不开。
String? netdiskWebFallbackUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'bdnetdisk' && scheme != 'baidunetdisk') return null;
  final surl = uri.queryParameters['surl']?.trim() ?? '';
  if (surl.isEmpty) return null;
  final clean = surl.startsWith('1') && surl.length > 20 ? surl.substring(1) : surl;
  final pwd = uri.queryParameters['pwd']?.trim() ?? '';
  return Uri.https('pan.baidu.com', '/wap/init', {
    'surl': clean,
    if (pwd.isNotEmpty) 'pwd': pwd,
  }).toString();
}
