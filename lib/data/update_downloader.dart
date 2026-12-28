import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'updater.dart';

/// 应用内更新下载状态。
enum UpdateDownloadState {
  idle,
  downloading,
  verifying,
  ready,
  needPermission,
  failed,
  cancelled,
}

/// 调起系统安装器 / 打开安装包时的结果。
enum UpdateInstallStatus { launched, needPermission, failed }

/// Android 原生安装通道封装，以及桌面端用系统默认程序打开安装包的兜底。
///
/// Android 通道名为 `frosted/updater`，方法约定与 Hobo 的 `hobo/updater` 一致：
/// `installApk({path}) -> 'launched' | 'need_permission' | 其它`、
/// `canRequestPackageInstalls() -> bool`、`openInstallPermissionSettings() -> bool`。
/// 原生端未注册通道时全部安全降级为失败，不会在测试或未实现平台上拉起进程。
abstract final class UpdateInstaller {
  static const MethodChannel channel = MethodChannel('frosted/updater');

  /// 仅用于测试：覆盖平台判断，避免在桌面宿主机单测里真的拉起安装器/资源管理器。
  static TargetPlatform? debugPlatformOverride;

  /// 仅用于测试：替换桌面端的系统打开逻辑，便于断言走了哪条路径而不真的启动进程。
  static Future<bool> Function(String path)? debugOpenOverride;

  static bool get _isFlutterTest {
    if (Platform.environment['FLUTTER_TEST'] == 'true') return true;
    final exe = Platform.resolvedExecutable.toLowerCase().replaceAll('\\', '/');
    return exe.contains('flutter_tester');
  }

  /// 安装/打开动作实际走的平台；单测或无平台环境返回 null。
  static TargetPlatform? get activePlatform {
    if (kIsWeb) return null;
    final override = debugPlatformOverride;
    if (override != null) return override;
    if (_isFlutterTest) return null;
    if (Platform.isAndroid) return TargetPlatform.android;
    if (Platform.isWindows) return TargetPlatform.windows;
    if (Platform.isMacOS) return TargetPlatform.macOS;
    if (Platform.isLinux) return TargetPlatform.linux;
    if (Platform.isIOS) return TargetPlatform.iOS;
    return null;
  }

  static bool get isSupported {
    final platform = activePlatform;
    return platform == TargetPlatform.android ||
        platform == TargetPlatform.windows ||
        platform == TargetPlatform.macOS ||
        platform == TargetPlatform.linux;
  }

  static Future<bool> canRequestPackageInstalls() async {
    if (activePlatform != TargetPlatform.android) return false;
    try {
      return (await channel.invokeMethod<bool>('canRequestPackageInstalls')) ??
          false;
    } on Object {
      return false;
    }
  }

  static Future<bool> openInstallPermissionSettings() async {
    if (activePlatform != TargetPlatform.android) return false;
    try {
      return (await channel.invokeMethod<bool>(
            'openInstallPermissionSettings',
          )) ??
          false;
    } on Object {
      return false;
    }
  }

  /// Android 调起系统安装器；桌面用系统默认程序打开安装包；iOS 不支持应用内安装。
  static Future<UpdateInstallStatus> installPackage(String path) async {
    final platform = activePlatform;
    if (platform == null) return UpdateInstallStatus.failed;
    if (platform == TargetPlatform.android) {
      try {
        final result = await channel.invokeMethod<String>('installApk', {
          'path': path,
        });
        return switch (result) {
          'launched' => UpdateInstallStatus.launched,
          'need_permission' => UpdateInstallStatus.needPermission,
          _ => UpdateInstallStatus.failed,
        };
      } on Object {
        return UpdateInstallStatus.failed;
      }
    }
    if (platform == TargetPlatform.iOS) return UpdateInstallStatus.failed;
    try {
      final override = debugOpenOverride;
      final opened = override != null
          ? await override(path)
          : await _openWithSystem(platform, path);
      return opened ? UpdateInstallStatus.launched : UpdateInstallStatus.failed;
    } on Object {
      return UpdateInstallStatus.failed;
    }
  }

  static Future<bool> _openWithSystem(
    TargetPlatform platform,
    String path,
  ) async {
    switch (platform) {
      case TargetPlatform.windows:
        // explorer.exe 的退出码在成功打开时也可能非 0，和现有 openInBrowser 一样不检查。
        await Process.run('explorer.exe', [path]);
        return true;
      case TargetPlatform.macOS:
        return (await Process.run('open', [path])).exitCode == 0;
      case TargetPlatform.linux:
        return (await Process.run('xdg-open', [path])).exitCode == 0;
      default:
        return false;
    }
  }
}

/// 从 HTTP `Content-Range`（例如 `bytes 100-199/500`）解析资源总字节数。
int parseContentRangeTotal(String? header) {
  if (header == null) return 0;
  final match = RegExp(r'/(\d+)\s*$').firstMatch(header.trim());
  if (match == null) return 0;
  return int.tryParse(match.group(1)!) ?? 0;
}

const _updateFileExtensions = <String>[
  '.apk',
  '.ipa',
  '.msixbundle',
  '.msix',
  '.zip',
  '.dmg',
  '.exe',
  '.tar.gz',
  '.appimage',
];

String _fallbackExtensionForPlatform(TargetPlatform platform) =>
    switch (platform) {
      TargetPlatform.android => '.apk',
      TargetPlatform.iOS => '.ipa',
      TargetPlatform.windows => '.msix',
      TargetPlatform.macOS => '.zip',
      TargetPlatform.linux => '.tar.gz',
      TargetPlatform.fuchsia => '.zip',
    };

/// 清理附件文件名，避免路径穿越或非法字符；不是可识别的安装包名时退回
/// `tiebafrosted-<version><fallbackExtension>`。
String sanitizeUpdateFileName(
  String rawName,
  String version, {
  String fallbackExtension = '.apk',
}) {
  var base = p
      .basename(rawName.trim())
      .replaceAll(RegExp(r'[^\w.\-]'), '_')
      .replaceFirst(RegExp(r'^\.+'), '');
  final lower = base.toLowerCase();
  final hasPackageExt = _updateFileExtensions.any(
    (ext) => lower.endsWith(ext) && base.length > ext.length,
  );
  if (hasPackageExt) return base;
  final safeVer = version.trim().replaceAll(RegExp(r'[^\w.\-]'), '_');
  var ext = fallbackExtension.trim().toLowerCase();
  if (ext.isEmpty) ext = '.apk';
  if (!ext.startsWith('.')) ext = '.$ext';
  return 'tiebafrosted-${safeVer.isEmpty ? 'update' : safeVer}$ext';
}

/// 格式化字节数为易读文案。
String formatTransferBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(kb >= 100 ? 0 : 1)} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
}

/// 格式化下载速率为易读文案。
String formatTransferSpeed(double bytesPerSecond) {
  if (bytesPerSecond <= 1) return '';
  final rounded = bytesPerSecond.round();
  return '${formatTransferBytes(rounded)}/s';
}

/// 内建更新包下载器：
/// - 支持 HTTPS 流式下载与 HTTP Range 断点续传（`.part` 暂存，完成后原子重命名）；
/// - 附件带 GitHub `digest` 时自动做 SHA-256 校验，并核对声明的附件大小；
/// - 单例持有状态，关闭弹窗后可继续在后台下载并在设置/再次打开弹窗时恢复进度；
/// - 取消会中止连接并清理 `.part`；失败后可重试，服务端支持 Range 时从断点续传。
class UpdateDownloader extends ChangeNotifier {
  UpdateDownloader({
    Future<Directory> Function()? cacheDirProvider,
    bool allowHttpForTest = false,
  }) : _cacheDirProvider = cacheDirProvider,
       _allowHttpForTest = allowHttpForTest;

  static final UpdateDownloader instance = UpdateDownloader();

  final Future<Directory> Function()? _cacheDirProvider;
  final bool _allowHttpForTest;

  UpdateDownloadState _state = UpdateDownloadState.idle;
  UpdateInfo? _info;
  int _received = 0;
  int _total = 0;
  double _bytesPerSecond = 0;
  String? _filePath;
  String? _error;

  HttpClient? _activeClient;
  bool _cancelRequested = false;
  int _taskToken = 0;
  Completer<void>? _activeCompletion;

  UpdateDownloadState get state => _state;
  UpdateInfo? get info => _info;
  int get received => _received;
  int get total => _total;
  double get bytesPerSecond => _bytesPerSecond;
  String? get filePath => _filePath;
  String? get error => _error;

  bool get isBusy =>
      _state == UpdateDownloadState.downloading ||
      _state == UpdateDownloadState.verifying;

  double? get progress {
    if (_total <= 0) return null;
    return (_received / _total).clamp(0.0, 1.0).toDouble();
  }

  Future<Directory> _updatesDir() async {
    final base = _cacheDirProvider != null
        ? await _cacheDirProvider()
        : await getTemporaryDirectory();
    final dir = Directory(p.join(base.path, 'updates'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  bool _isAllowedUri(Uri? uri) {
    if (uri == null || uri.host.isEmpty) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') return true;
    return _allowHttpForTest && scheme == 'http';
  }

  String _resolveFileName(UpdateInfo info) {
    var raw = info.fileName.trim();
    if (raw.isEmpty) {
      final uri = Uri.tryParse(info.downloadUrl.trim());
      if (uri != null && uri.pathSegments.isNotEmpty) {
        raw = uri.pathSegments.last;
      }
    }
    return sanitizeUpdateFileName(
      raw,
      info.version,
      fallbackExtension: _fallbackExtensionForPlatform(defaultTargetPlatform),
    );
  }

  bool _samePackage(UpdateInfo info) {
    final current = _info;
    if (current == null) return false;
    return current.downloadUrl == info.downloadUrl &&
        current.version == info.version &&
        current.sha256.toLowerCase() == info.sha256.toLowerCase() &&
        current.size == info.size &&
        _resolveFileName(current) == _resolveFileName(info);
  }

  /// 开始（或续传）下载指定版本的安装包。
  /// 同一版本正在下载时保持原任务；已校验落盘时直接进入 [UpdateDownloadState.ready]。
  Future<bool> start(UpdateInfo info) async {
    final url = info.downloadUrl.trim();
    final uri = Uri.tryParse(url);
    final samePackage = _samePackage(info);

    if (isBusy && samePackage) return false;

    if (_state == UpdateDownloadState.ready &&
        samePackage &&
        _filePath != null &&
        File(_filePath!).existsSync()) {
      return true;
    }

    // 切到新任务时先中断旧连接。
    _abortActiveClient();
    final token = ++_taskToken;
    final completion = Completer<void>();
    _activeCompletion = completion;
    _cancelRequested = false;
    _info = info;
    _error = null;
    _filePath = null;
    _bytesPerSecond = 0;
    _received = 0;
    _total = info.size;

    try {
      if (!info.hasDirectDownload) {
        _fail(token, '该版本未提供当前平台的安装包，请打开发布页下载');
        return false;
      }
      if (!_isAllowedUri(uri)) {
        _fail(token, url.isEmpty ? '该版本未提供安装包下载地址' : '不支持的下载地址（仅支持 HTTPS）');
        return false;
      }

      final Directory dir;
      try {
        dir = await _updatesDir();
      } on Object catch (e) {
        if (token != _taskToken || _cancelRequested) return false;
        _fail(token, '无法准备更新下载目录：$e');
        return false;
      }
      if (token != _taskToken || _cancelRequested) return false;

      final fileName = _resolveFileName(info);
      final finalFile = File(p.join(dir.path, fileName));
      final partFile = File('${finalFile.path}.part');

      try {
        if (await _isCachedFileValid(finalFile, info)) {
          if (token != _taskToken || _cancelRequested) return false;
          _received = await finalFile.length();
          _total = _received;
          _filePath = finalFile.path;
          _bytesPerSecond = 0;
          _state = UpdateDownloadState.ready;
          notifyListeners();
          return true;
        }
        if (token != _taskToken || _cancelRequested) return false;
        // 清理其它旧版本的安装包与临时文件，避免缓存越积越大。
        await _cleanOtherFiles(dir, keepNames: {fileName, '$fileName.part'});
      } on Object catch (e) {
        if (token != _taskToken || _cancelRequested) return false;
        _fail(token, '读取本地更新缓存失败：$e');
        return false;
      }
      if (token != _taskToken || _cancelRequested) return false;

      _state = UpdateDownloadState.downloading;
      try {
        _received = await partFile.exists() ? await partFile.length() : 0;
      } on Object catch (e) {
        if (token != _taskToken) return false;
        _fail(token, '读取未完成的下载文件失败：$e');
        return false;
      }
      if (token != _taskToken || _cancelRequested) return false;
      if (_total > 0 && _received > _total) {
        try {
          await partFile.delete();
        } on Object {
          // 清理失败时下面的请求仍会从 0 开始覆盖写入。
        }
        if (token != _taskToken || _cancelRequested) return false;
        _received = 0;
      }
      notifyListeners();

      var retriedAfter416 = false;
      while (token == _taskToken && !_cancelRequested) {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 15)
          ..autoUncompress = false
          ..userAgent = 'TiebaFrosted';
        _activeClient = client;
        IOSink? sink;
        try {
          final existingBytes = await partFile.exists()
              ? await partFile.length()
              : 0;
          if (token != _taskToken || _cancelRequested) return false;
          final request = await client
              .getUrl(uri!)
              .timeout(const Duration(seconds: 20));
          request.followRedirects = true;
          request.maxRedirects = 8;
          request.headers.set(HttpHeaders.userAgentHeader, 'TiebaFrosted');
          request.headers.set(
            HttpHeaders.acceptHeader,
            'application/octet-stream,*/*',
          );
          if (existingBytes > 0) {
            request.headers.set(
              HttpHeaders.rangeHeader,
              'bytes=$existingBytes-',
            );
          }
          final response = await request.close().timeout(
            const Duration(seconds: 25),
          );
          if (token != _taskToken || _cancelRequested) return false;

          if (response.statusCode == HttpStatus.requestedRangeNotSatisfiable &&
              existingBytes > 0 &&
              !retriedAfter416) {
            retriedAfter416 = true;
            await response.drain<void>();
            if (token != _taskToken || _cancelRequested) return false;
            if (await partFile.exists()) await partFile.delete();
            if (token != _taskToken || _cancelRequested) return false;
            _received = 0;
            notifyListeners();
            continue;
          }

          final isPartial =
              response.statusCode == HttpStatus.partialContent &&
              existingBytes > 0;
          if (!isPartial && response.statusCode != HttpStatus.ok) {
            await response.drain<void>();
            _fail(token, '下载失败（HTTP ${response.statusCode}）');
            return false;
          }

          final startOffset = isPartial ? existingBytes : 0;
          final contentLength = response.contentLength;
          final rangeTotal = isPartial
              ? parseContentRangeTotal(
                  response.headers.value(HttpHeaders.contentRangeHeader),
                )
              : 0;
          final resolvedTotal = rangeTotal > 0
              ? rangeTotal
              : (contentLength > 0
                    ? startOffset + contentLength
                    : (info.size > 0 ? info.size : 0));

          _received = startOffset;
          _total = resolvedTotal;
          _bytesPerSecond = 0;
          notifyListeners();

          final activeSink = partFile.openWrite(
            mode: isPartial ? FileMode.append : FileMode.write,
          );
          sink = activeSink;
          final stopwatch = Stopwatch()..start();
          var lastNotifyMs = 0;
          var windowBytes = 0;
          var windowStartMs = 0;
          var downloadedNow = 0;

          await for (final chunk in response.timeout(
            const Duration(seconds: 30),
          )) {
            if (token != _taskToken || _cancelRequested) {
              await activeSink.close();
              sink = null;
              return false;
            }
            activeSink.add(chunk);
            downloadedNow += chunk.length;
            _received = startOffset + downloadedNow;
            windowBytes += chunk.length;
            final elapsed = stopwatch.elapsedMilliseconds;
            if (elapsed - lastNotifyMs >= 100) {
              final dtMs = elapsed - windowStartMs;
              if (dtMs >= 200) {
                final instant = windowBytes * 1000.0 / dtMs;
                _bytesPerSecond = _bytesPerSecond <= 0
                    ? instant
                    : _bytesPerSecond * 0.65 + instant * 0.35;
                windowBytes = 0;
                windowStartMs = elapsed;
              }
              lastNotifyMs = elapsed;
              notifyListeners();
            }
          }

          await activeSink.flush();
          await activeSink.close();
          sink = null;

          if (token != _taskToken || _cancelRequested) return false;

          if (contentLength > 0 && downloadedNow != contentLength) {
            _fail(token, '下载未完成，连接已中断，可点击重试继续下载');
            return false;
          }

          if (info.size > 0) {
            final actualLength = await partFile.length();
            if (token != _taskToken || _cancelRequested) return false;
            if (actualLength != info.size) {
              _fail(
                token,
                '安装包大小不匹配（应为 ${info.size} 字节，实际 $actualLength 字节），请重试或打开发布页下载',
              );
              return false;
            }
          }

          final expectedSha = info.sha256.trim().toLowerCase();
          if (expectedSha.isNotEmpty) {
            _state = UpdateDownloadState.verifying;
            _bytesPerSecond = 0;
            notifyListeners();
            final actualSha = await _computeSha256(partFile);
            if (token != _taskToken || _cancelRequested) return false;
            if (actualSha != expectedSha) {
              if (await partFile.exists()) await partFile.delete();
              _fail(token, '安装包校验失败（SHA-256 不匹配），请重新下载');
              return false;
            }
          }

          if (token != _taskToken || _cancelRequested) return false;
          if (await finalFile.exists()) await finalFile.delete();
          if (token != _taskToken || _cancelRequested) return false;
          await partFile.rename(finalFile.path);
          if (token != _taskToken || _cancelRequested) {
            try {
              if (await finalFile.exists()) await finalFile.delete();
            } on Object {
              // 清理竞态失败不影响取消状态。
            }
            return false;
          }
          _filePath = finalFile.path;
          _received = await finalFile.length();
          _total = _received;
          _bytesPerSecond = 0;
          _state = UpdateDownloadState.ready;
          notifyListeners();
          return true;
        } on TimeoutException {
          if (token != _taskToken || _cancelRequested) return false;
          _fail(token, '下载超时，可点击重试继续下载');
          return false;
        } on SocketException {
          if (token != _taskToken || _cancelRequested) return false;
          _fail(token, '网络连接失败，请检查网络或代理后重试');
          return false;
        } on Object catch (e) {
          if (token != _taskToken || _cancelRequested) return false;
          _fail(token, '下载失败：$e');
          return false;
        } finally {
          if (sink != null) {
            try {
              await sink.close();
            } on Object {
              // 忽略关闭异常。
            }
          }
          if (identical(_activeClient, client)) _activeClient = null;
          client.close(force: true);
        }
      }
      return false;
    } finally {
      if (identical(_activeCompletion, completion)) _activeCompletion = null;
      if (!completion.isCompleted) completion.complete();
    }
  }

  /// 取消当前下载并清理 `.part` 临时文件；服务端支持 Range 时重试可续传。
  Future<void> cancel() async {
    if (!isBusy) return;
    _cancelRequested = true;
    _taskToken++;
    _abortActiveClient();
    final currentInfo = _info;
    final pending = _activeCompletion?.future;
    _bytesPerSecond = 0;
    _error = null;
    _state = UpdateDownloadState.cancelled;
    notifyListeners();
    if (pending != null) {
      try {
        await pending.timeout(const Duration(seconds: 3));
      } on Object {
        // 超时后仍继续尝试清理临时文件。
      }
    }
    if (currentInfo != null) {
      try {
        final dir = await _updatesDir();
        final fileName = _resolveFileName(currentInfo);
        final partFile = File(p.join(dir.path, '$fileName.part'));
        if (await partFile.exists()) await partFile.delete();
      } on Object {
        // 清理失败不影响取消状态。
      }
    }
  }

  /// 调起系统安装器（Android）或用系统默认程序打开已下载的安装包（桌面）。
  Future<UpdateInstallStatus> install() async {
    final path = _filePath;
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      _state = UpdateDownloadState.failed;
      _bytesPerSecond = 0;
      _error = '安装包文件已失效，请重新下载';
      notifyListeners();
      return UpdateInstallStatus.failed;
    }
    final status = await UpdateInstaller.installPackage(path);
    if (status == UpdateInstallStatus.needPermission) {
      _state = UpdateDownloadState.needPermission;
      _error = null;
      notifyListeners();
    } else if (status == UpdateInstallStatus.launched) {
      _state = UpdateDownloadState.ready;
      _error = null;
      notifyListeners();
    } else {
      _state = UpdateDownloadState.failed;
      _bytesPerSecond = 0;
      _error = switch (UpdateInstaller.activePlatform) {
        TargetPlatform.iOS => '当前平台不支持应用内安装，请前往发布页获取安装方式',
        TargetPlatform.android => '无法调起系统安装器，请改用浏览器下载安装包',
        TargetPlatform.windows ||
        TargetPlatform.macOS ||
        TargetPlatform.linux => '无法打开已下载的安装包，请改用浏览器下载或手动打开下载目录中的文件',
        _ => '当前环境无法调起安装，请改用浏览器下载安装包',
      };
      notifyListeners();
    }
    return status;
  }

  /// 回到前台后刷新「未知来源安装权限」状态。
  Future<void> recheckInstallPermission() async {
    if (_state != UpdateDownloadState.needPermission) return;
    final granted = await UpdateInstaller.canRequestPackageInstalls();
    if (granted && _state == UpdateDownloadState.needPermission) {
      _state = UpdateDownloadState.ready;
      _error = null;
      notifyListeners();
    }
  }

  void _abortActiveClient() {
    final client = _activeClient;
    _activeClient = null;
    client?.close(force: true);
  }

  void _fail(int token, String message) {
    if (token != _taskToken) return;
    _bytesPerSecond = 0;
    _error = message;
    _state = UpdateDownloadState.failed;
    notifyListeners();
  }

  Future<bool> _isCachedFileValid(File file, UpdateInfo info) async {
    if (!await file.exists()) return false;
    final len = await file.length();
    if (len <= 0) return false;
    if (info.size > 0 && len != info.size) return false;
    final expectedSha = info.sha256.trim().toLowerCase();
    if (expectedSha.isNotEmpty) {
      final actual = await _computeSha256(file);
      if (actual != expectedSha) return false;
    }
    return true;
  }

  Future<String> _computeSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase();
  }

  Future<void> _cleanOtherFiles(
    Directory dir, {
    required Set<String> keepNames,
  }) async {
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!keepNames.contains(name)) {
          await entity.delete();
        }
      }
    } on Object {
      // 忽略清理异常。
    }
  }
}
