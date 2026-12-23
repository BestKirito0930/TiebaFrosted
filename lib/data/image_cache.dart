import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'native_http.dart';

// 动图判定统一收在 core/image_url.dart；这里转出一份，历史调用点不用改。
import '../core/image_url.dart' show isAnimatedImageBytes;
export '../core/image_url.dart' show looksAnimatedImageUrl;

const Map<String, String> tiebaImageHeaders = {
  'User-Agent': 'bdtb for Android 12.64.1.1',
  'Referer': 'https://tieba.baidu.com/',
  'Accept': 'image/webp,image/apng,image/*,*/*;q=0.8',
};

const Map<String, String> tiebaNoRefererHeaders = {
  'User-Agent': 'bdtb for Android 12.64.1.1',
  'Accept': 'image/webp,image/apng,image/*,*/*;q=0.8',
};

String normalizeTiebaImageUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('//')) return 'https:$trimmed';
  return trimmed;
}

/// 将解码目标宽度量化到固定档位，避免同一 URL 因控件尺寸微小差异在
/// `ImageCache` 中分裂出多份缓存并触发重复解码。
int quantizeImageCacheWidth(int rawWidth) {
  if (rawWidth <= 160) return 160;
  if (rawWidth <= 320) return 320;
  if (rawWidth <= 540) return 540;
  if (rawWidth <= 768) return 768;
  if (rawWidth <= 1080) return 1080;
  return 1440;
}

/// 计算安全的图片解码目标宽度（仅降采样、不放大，并对超长图限宽防 RGBA 显存冲垮 ImageCache）。
///
/// [requestedWidth] 为 `null` 时（如全屏原图查看器）不做任何限宽干预。
int? safeDecodeTargetWidth({
  required int intrinsicWidth,
  required int intrinsicHeight,
  required int? requestedWidth,
}) {
  if (requestedWidth == null || requestedWidth <= 0) return null;
  if (intrinsicWidth <= 0 || intrinsicHeight <= 0) return null;
  var target = requestedWidth;
  // 超长截屏保护：高宽比 > 3 时强制限宽并控制总像素面积，防止单张解码成数十 MB 位图冲空缓存池。
  if (intrinsicHeight > intrinsicWidth * 3) {
    target = math.min(target, 540);
    const maxLongImagePixels = 4 * 1000 * 1000;
    final ratio = intrinsicHeight / intrinsicWidth;
    final areaSafeWidth = math.sqrt(maxLongImagePixels / ratio).floor();
    if (areaSafeWidth < target) {
      target = areaSafeWidth.clamp(240, target);
    }
  }
  if (intrinsicWidth <= target) return null;
  return target;
}

/// 统一二级图片缓存：
/// - L1: Flutter `PaintingBinding.instance.imageCache`（解码纹理，按量化宽度复用）
/// - L2: 进程内热字节 LRU（免除缩略图 -> 原尺寸重解码时的磁盘与网络 IO）
/// - L3: 本地磁盘 LRU（`tieba_image_cache/`，原子写入 + 后台容量裁剪）
/// - 并发请求合并（in-flight dedup）+ Referer 自动回退记忆。
class TiebaImageCache {
  TiebaImageCache({
    Dio? dio,
    Future<Directory?> Function()? cacheDirProvider,
    this.maxMemoryBytes = 16 * 1024 * 1024,
    this.maxSingleMemoryEntryBytes = 4 * 1024 * 1024,
    this.maxDiskBytes = 180 * 1024 * 1024,
    this.maxDiskFiles = 2500,
  }) : _dio = dio ?? _createDefaultDio(),
       _cacheDirProvider = cacheDirProvider;

  static final TiebaImageCache instance = TiebaImageCache();

  static Dio _createDefaultDio() => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 25),
      responseType: ResponseType.bytes,
      followRedirects: true,
      maxRedirects: 5,
      validateStatus: (status) => status != null && status < 500,
    ),
  )..httpClientAdapter = createFrostedHttpAdapter();

  final int maxMemoryBytes;
  final int maxSingleMemoryEntryBytes;
  final int maxDiskBytes;
  final int maxDiskFiles;

  Dio _dio;
  final Future<Directory?> Function()? _cacheDirProvider;

  final LinkedHashMap<String, Uint8List> _memBytes =
      LinkedHashMap<String, Uint8List>();
  int _currentMemoryBytes = 0;

  final Map<String, Future<Uint8List>> _inFlight = {};
  final LinkedHashSet<String> _noRefererUrls = LinkedHashSet<String>();

  /// 每个 URL 的缓存代次。
  ///
  /// 头像这类「地址不变、内容会换」的图没法靠 URL 变体破缓存：上传完新头像，
  /// 服务端经常把内容换到同一个 portrait 路径下。把代次抬一格，`Image` 拿到的
  /// provider key 就变了，已经挂在树上的控件会重新解析并回源取新字节。
  final Map<String, int> _urlRevisions = {};

  Future<Directory?>? _dirFuture;
  int _generation = 0;
  int _writesSinceTrim = 0;
  DateTime? _lastTrimAt;
  bool _trimming = false;
  int _tmpSeq = 0;

  /// 允许在应用启动时替换底层 Dio（例如复用代理配置或测试注入）。
  void configure({Dio? dio}) {
    if (dio != null) _dio = dio;
  }

  /// 计算 URL 对应的稳定磁盘文件名（SHA-256 前 32 位）。
  static String cacheKeyForUrl(String normalizedUrl) {
    final digest = sha256.convert(utf8.encode(normalizedUrl));
    return digest.toString().substring(0, 32);
  }

  /// 同步查询内存热字节缓存（命中时自动续期 LRU）。
  Uint8List? peekMemoryBytes(String rawUrl) {
    final url = normalizeTiebaImageUrl(rawUrl);
    if (url.isEmpty) return null;
    final bytes = _memBytes.remove(url);
    if (bytes != null) {
      _memBytes[url] = bytes;
    }
    return bytes;
  }

  /// 判断 URL 是否已存在于内存字节缓存或磁盘缓存。
  Future<bool> hasCached(String rawUrl) async {
    final url = normalizeTiebaImageUrl(rawUrl);
    if (url.isEmpty) return false;
    if (_memBytes.containsKey(url)) return true;
    final file = await _fileForUrl(url);
    if (file == null) return false;
    return file.exists();
  }

  /// 某一 URL 当前的缓存代次（没作废过就是 0）。
  int revisionOf(String rawUrl) {
    final url = normalizeTiebaImageUrl(rawUrl);
    if (url.isEmpty) return 0;
    return _urlRevisions[url] ?? 0;
  }

  /// 作废单个 URL 的全部缓存：内存字节、磁盘文件、Flutter 解码缓存，最后抬代次。
  ///
  /// 用在「同一个地址换了内容」的场景（换头像）。整仓清空（[clear]）代价太大，
  /// 会让信息流里所有图重新下载一遍，所以单独开一条按 URL 的作废通道。
  Future<void> evictUrl(String rawUrl) async {
    final url = normalizeTiebaImageUrl(rawUrl);
    if (url.isEmpty) return;
    final revision = revisionOf(url);
    // 1. 解码缓存按 (url, cacheWidth, scale) 索引：所有档位都要踢掉，
    //    否则底栏 28dp 的头像与主页 64dp 的头像会各留一份旧图。
    for (final width in const <int?>[null, 160, 320, 540, 768, 1080, 1440]) {
      PaintingBinding.instance.imageCache.evict(
        TiebaCachedImageProvider._(url, width, 1.0, this, revision),
      );
    }
    // 2. 内存热字节与在途请求
    final bytes = _memBytes.remove(url);
    if (bytes != null) _currentMemoryBytes -= bytes.length;
    _inFlight.remove(url);
    // 3. 磁盘缓存
    final file = await _fileForUrl(url);
    if (file != null) await _safeDelete(file);
    // 4. 抬代次：之后再 build 的 provider 与刚才那份不相等，Image 会重新加载。
    _urlRevisions[url] = revision + 1;
  }

  /// 获取图片原始字节：优先内存 LRU -> 磁盘缓存 -> 合并中的网络请求 -> 新下载。
  Future<Uint8List> getBytes(String rawUrl) {
    final url = normalizeTiebaImageUrl(rawUrl);
    if (url.isEmpty) {
      return Future<Uint8List>.error(StateError('图片地址为空'));
    }

    final memHit = peekMemoryBytes(url);
    if (memHit != null) {
      return SynchronousFuture<Uint8List>(memHit);
    }

    final existing = _inFlight[url];
    if (existing != null) return existing;

    final future = _resolveBytes(url);
    _inFlight[url] = future;
    future.whenComplete(() {
      if (identical(_inFlight[url], future)) {
        _inFlight.remove(url);
      }
    });
    return future;
  }

  /// 静默预拉取到内存/磁盘缓存（用于大图画廊相邻页预加载）。
  Future<void> prefetch(String rawUrl) async {
    final url = normalizeTiebaImageUrl(rawUrl);
    if (url.isEmpty) return;
    if (_memBytes.containsKey(url)) return;
    try {
      await getBytes(url);
    } on Object {
      // 预加载失败静默忽略，真正渲染时再走错误展示
    }
  }

  /// 统计磁盘图片缓存占用字节数。
  Future<int> diskUsageBytes() async {
    final dir = await _resolveCacheDir();
    if (dir == null || !await dir.exists()) return 0;
    var total = 0;
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File && entity.path.endsWith('.img')) {
          try {
            total += await entity.length();
          } on Object {
            // 忽略并发删除的文件
          }
        }
      }
    } on Object {
      return total;
    }
    return total;
  }

  /// 清理内存字节缓存、磁盘缓存以及（可选）Flutter 解码图内存缓存。
  Future<void> clear({bool includeFlutterImageCache = true}) async {
    _generation++;
    _memBytes.clear();
    _currentMemoryBytes = 0;
    _noRefererUrls.clear();
    if (includeFlutterImageCache) {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    }
    final dir = await _resolveCacheDir();
    if (dir == null || !await dir.exists()) return;
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File) {
          try {
            await entity.delete();
          } on Object {
            // 忽略单文件清理失败
          }
        }
      }
    } on Object {
      // 忽略目录遍历异常
    }
  }

  Future<Uint8List> _resolveBytes(String url) async {
    final gen = _generation;
    // 这个 URL 的代次：下载途中如果被 evictUrl 作废过，下载回来的旧字节
    // 就不能再写回内存/磁盘，否则会把刚作废的缓存又「复活」成旧图。
    final revision = revisionOf(url);
    bool stillCurrent() =>
        gen == _generation && revisionOf(url) == revision;
    // 1. 检查磁盘缓存
    final file = await _fileForUrl(url);
    if (file != null && gen == _generation) {
      try {
        if (await file.exists()) {
          final diskBytes = await file.readAsBytes();
          if (diskBytes.isNotEmpty && !_looksLikeHtmlError(diskBytes)) {
            if (gen == _generation) {
              _putMemory(url, diskBytes);
              unawaited(_touchFileIfStale(file));
            }
            return diskBytes;
          }
          // 清理损坏或空缓存文件
          unawaited(_safeDelete(file));
        }
      } on Object {
        // 读盘异常时自动回退网络拉取
      }
    }

    // 2. 网络拉取（自动 Referer 回退并记住）
    final downloaded = await _downloadWithFallback(url);
    if (stillCurrent()) {
      _putMemory(url, downloaded);
      if (file != null) {
        unawaited(_writeAtomic(file, downloaded, gen, url: url, revision: revision));
      }
    }
    return downloaded;
  }

  Future<Uint8List> _downloadWithFallback(String url) async {
    final skipReferer = _noRefererUrls.contains(url);
    if (!skipReferer) {
      final first = await _tryDownload(url, tiebaImageHeaders);
      if (first != null) return first;
      final retry = await _tryDownload(url, tiebaNoRefererHeaders);
      if (retry != null) {
        _rememberNoReferer(url);
        return retry;
      }
      throw StateError('加载图片失败');
    }

    final direct = await _tryDownload(url, tiebaNoRefererHeaders);
    if (direct != null) return direct;
    final withReferer = await _tryDownload(url, tiebaImageHeaders);
    if (withReferer != null) {
      _noRefererUrls.remove(url);
      return withReferer;
    }
    throw StateError('加载图片失败');
  }

  Future<Uint8List?> _tryDownload(
    String url,
    Map<String, String> headers,
  ) async {
    try {
      final resp = await _dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          headers: headers,
          validateStatus: (status) => status != null && status < 500,
        ),
      );
      final code = resp.statusCode ?? 0;
      if (code < 200 || code >= 300) return null;
      final data = resp.data;
      if (data == null || data.isEmpty) return null;
      final bytes = data is Uint8List ? data : Uint8List.fromList(data);
      if (_looksLikeHtmlError(bytes)) return null;
      return bytes;
    } on Object {
      return null;
    }
  }

  bool _looksLikeHtmlError(Uint8List bytes) {
    if (bytes.length < 5) return false;
    var i = 0;
    while (i < bytes.length && i < 16 && (bytes[i] == 0x20 || bytes[i] == 0x0A || bytes[i] == 0x0D || bytes[i] == 0x09)) {
      i++;
    }
    if (i + 5 > bytes.length) return false;
    if (bytes[i] != 0x3C) return false; // '<'
    final prefix = String.fromCharCodes(
      bytes.sublist(i, (i + 15).clamp(0, bytes.length)),
    ).toLowerCase();
    return prefix.startsWith('<!doctype') ||
        prefix.startsWith('<html') ||
        prefix.startsWith('<head') ||
        prefix.startsWith('<body') ||
        prefix.startsWith('<?xml');
  }

  void _rememberNoReferer(String url) {
    _noRefererUrls.remove(url);
    _noRefererUrls.add(url);
    while (_noRefererUrls.length > 512) {
      _noRefererUrls.remove(_noRefererUrls.first);
    }
  }

  void _putMemory(String url, Uint8List bytes) {
    if (bytes.length > maxSingleMemoryEntryBytes || maxMemoryBytes <= 0) return;
    final old = _memBytes.remove(url);
    if (old != null) _currentMemoryBytes -= old.length;
    _memBytes[url] = bytes;
    _currentMemoryBytes += bytes.length;
    while (_currentMemoryBytes > maxMemoryBytes && _memBytes.isNotEmpty) {
      final oldestKey = _memBytes.keys.first;
      final evicted = _memBytes.remove(oldestKey);
      if (evicted != null) _currentMemoryBytes -= evicted.length;
    }
  }

  Future<Directory?> _resolveCacheDir() {
    return _dirFuture ??= _initCacheDir();
  }

  Future<Directory?> _initCacheDir() async {
    try {
      final base = _cacheDirProvider != null
          ? await _cacheDirProvider()
          : await getTemporaryDirectory();
      if (base == null) return null;
      final dir = Directory(p.join(base.path, 'tieba_image_cache'));
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } on Object {
      // 单元测试无 path_provider 插件时优雅退化为纯内存缓存
      return null;
    }
  }

  Future<File?> _fileForUrl(String normalizedUrl) async {
    final dir = await _resolveCacheDir();
    if (dir == null) return null;
    return File(p.join(dir.path, '${cacheKeyForUrl(normalizedUrl)}.img'));
  }

  Future<void> _writeAtomic(
    File target,
    Uint8List bytes,
    int gen, {
    String? url,
    int? revision,
  }) async {
    bool stale() =>
        gen != _generation ||
        (url != null && revisionOf(url) != (revision ?? 0));
    if (stale()) return;
    final tmp = File('${target.path}.${_tmpSeq++}.tmp');
    try {
      await tmp.writeAsBytes(bytes, flush: false);
      if (stale()) {
        unawaited(_safeDelete(tmp));
        return;
      }
      if (await target.exists()) {
        try {
          await target.delete();
        } on Object {
          // Windows 上 rename 覆盖偶发冲突，先删旧文件再改名
        }
      }
      if (stale()) {
        unawaited(_safeDelete(tmp));
        return;
      }
      await tmp.rename(target.path);
      _writesSinceTrim++;
      _maybeScheduleTrim();
    } on Object {
      unawaited(_safeDelete(tmp));
    }
  }

  Future<void> _touchFileIfStale(File file) async {
    try {
      final stat = await file.stat();
      final now = DateTime.now();
      if (now.difference(stat.modified) > const Duration(hours: 1)) {
        await file.setLastModified(now);
      }
    } on Object {
      // 忽略触摸失败
    }
  }

  Future<void> _safeDelete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // 忽略清理异常
    }
  }

  void _maybeScheduleTrim() {
    if (_trimming) return;
    final now = DateTime.now();
    if (_writesSinceTrim < 30 &&
        _lastTrimAt != null &&
        now.difference(_lastTrimAt!) < const Duration(seconds: 30)) {
      return;
    }
    _writesSinceTrim = 0;
    _lastTrimAt = now;
    unawaited(trimDiskCache());
  }

  /// 按 LRU 裁剪超额磁盘缓存（保留约 85% 上限避免频繁触发）。
  Future<void> trimDiskCache() async {
    if (_trimming) return;
    _trimming = true;
    final gen = _generation;
    try {
      final dir = await _resolveCacheDir();
      if (dir == null || !await dir.exists() || gen != _generation) return;
      final entries = <({File file, int size, DateTime modified})>[];
      var totalSize = 0;
      await for (final entity in dir.list(followLinks: false)) {
        if (gen != _generation) return;
        if (entity is! File) continue;
        if (entity.path.endsWith('.tmp')) {
          unawaited(_safeDelete(entity));
          continue;
        }
        if (!entity.path.endsWith('.img')) continue;
        try {
          final stat = await entity.stat();
          entries.add((
            file: entity,
            size: stat.size,
            modified: stat.modified,
          ));
          totalSize += stat.size;
        } on Object {
          // 忽略并发消失的文件
        }
      }
      if (gen != _generation) return;
      if (totalSize <= maxDiskBytes && entries.length <= maxDiskFiles) return;

      entries.sort((a, b) => a.modified.compareTo(b.modified));
      final targetBytes = (maxDiskBytes * 0.85).round();
      final targetCount = (maxDiskFiles * 0.85).round();
      var remainingCount = entries.length;
      for (final item in entries) {
        if (gen != _generation) return;
        if (totalSize <= targetBytes && remainingCount <= targetCount) break;
        await _safeDelete(item.file);
        totalSize -= item.size;
        remainingCount--;
      }
    } on Object {
      // 忽略后台裁剪异常
    } finally {
      _trimming = false;
    }
  }
}

/// 绑定 [TiebaImageCache] 的自定义 ImageProvider：
/// - L1 由 Flutter `ImageCache` 以 `(normalizedUrl, cacheWidth, scale)` 索引
/// - L2/L3 复用统一字节缓存，避免同一图因不同展示尺寸或重进页面反复发网。
@immutable
class TiebaCachedImageProvider extends ImageProvider<TiebaCachedImageProvider> {
  /// 普通构造：代次自动取当前缓存代次，调用方不用关心作废细节。
  factory TiebaCachedImageProvider(
    String url, {
    int? cacheWidth,
    double scale = 1.0,
    TiebaImageCache? cache,
  }) {
    final resolved = cache ?? TiebaImageCache.instance;
    final normalized = normalizeTiebaImageUrl(url);
    return TiebaCachedImageProvider._(
      normalized,
      cacheWidth,
      scale,
      resolved,
      resolved.revisionOf(normalized),
    );
  }

  /// 显式给代次用：只有作废缓存时需要按「作废前那一代」构造 key 去踢解码缓存。
  const TiebaCachedImageProvider._(
    this.url,
    this.cacheWidth,
    this.scale,
    this._cache,
    this.revision,
  );

  final String url;
  final int? cacheWidth;
  final double scale;
  final int revision;
  final TiebaImageCache _cache;

  @override
  Future<TiebaCachedImageProvider> obtainKey(
    ImageConfiguration configuration,
  ) {
    return SynchronousFuture<TiebaCachedImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    TiebaCachedImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(key, decode),
      scale: key.scale,
      debugLabel: key.url,
      informationCollector: () => <DiagnosticsNode>[
        DiagnosticsProperty<ImageProvider>('Image provider', this),
        DiagnosticsProperty<TiebaCachedImageProvider>('Image key', key),
      ],
    );
  }

  Future<ui.Codec> _loadAsync(
    TiebaCachedImageProvider key,
    ImageDecoderCallback decode,
  ) async {
    try {
      final bytes = await key._cache.getBytes(key.url);
      final animated = isAnimatedImageBytes(bytes);
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      // 动图一律原尺寸解码：部分平台对带目标尺寸的多帧 GIF 只回第一帧，
      // 或把后续帧按首帧尺寸截断，表现就是「图能看但不动」（issue #38-2）。
      final targetWidth = animated ? null : key.cacheWidth;
      // 注意：dart:ui 的 instantiateImageCodecWithSize 会接管并自动释放 buffer，
      // 调用方不能再次调用 buffer.dispose()，否则会抛出异常导致所有图片解码失败。
      return await decode(
        buffer,
        getTargetSize: targetWidth == null
            ? null
            : (int intrinsicWidth, int intrinsicHeight) {
                final safeWidth = safeDecodeTargetWidth(
                  intrinsicWidth: intrinsicWidth,
                  intrinsicHeight: intrinsicHeight,
                  requestedWidth: targetWidth,
                );
                if (safeWidth != null) {
                  return ui.TargetImageSize(width: safeWidth);
                }
                return const ui.TargetImageSize();
              },
      );
    } on Object {
      scheduleMicrotask(() {
        PaintingBinding.instance.imageCache.evict(key);
      });
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TiebaCachedImageProvider &&
        other.url == url &&
        other.cacheWidth == cacheWidth &&
        other.scale == scale &&
        other.revision == revision &&
        identical(other._cache, _cache);
  }

  @override
  int get hashCode =>
      Object.hash(url, cacheWidth, scale, revision, identityHashCode(_cache));

  @override
  String toString() =>
      '${objectRuntimeType(this, 'TiebaCachedImageProvider')}("$url", '
      'cacheWidth: $cacheWidth, revision: $revision)';
}

/// 将字节数格式化为易读体积字符串（如 `12.4 MB`）。
String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
