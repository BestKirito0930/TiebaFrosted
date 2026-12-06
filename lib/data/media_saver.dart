import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/platform.dart';
import 'image_cache.dart';
import 'native_channels.dart';

/// 图片与视频的落盘。
///
/// Android / iOS 走系统相册（`NativeChannels` 的 MediaStore 通道）；Windows、
/// Linux、macOS 没有相册概念，写到用户目录下的「图片 / 视频」已知文件夹里，
/// 并把完整路径回给 UI——桌面上「已保存到系统相册」这句话是不成立的。
class MediaSaver {
  MediaSaver(this._dio);

  final Dio _dio;

  /// 桌面保存时在「图片 / 视频」下开的子目录名。
  static const String desktopFolderName = 'TiebaFrosted';

  /// 是否把文件直接写到「图片 / 视频」目录。
  ///
  /// 口径同 `NativeChannels.isDesktop`（`defaultTargetPlatform`）：widget 测试
  /// 跑在 Windows 机器上时不该悄悄改走桌面写盘分支。
  static bool get isDesktop => frostedIsDesktop;

  Future<({Uint8List bytes, String name})> _loadImagePayload(String url) async {
    final normalized = normalizeTiebaImageUrl(url);
    Uint8List bytes;
    try {
      bytes = await TiebaImageCache.instance.getBytes(normalized);
    } on Object {
      final resp = await _dio.get<List<int>>(
        normalized,
        options: Options(
          responseType: ResponseType.bytes,
          headers: tiebaImageHeaders,
        ),
      );
      bytes = Uint8List.fromList(resp.data ?? const []);
    }
    if (bytes.isEmpty) throw StateError('下载图片为空');
    final ext = _guessExt(normalized, defaultExt: 'jpg');
    final name = 'tiebafrosted_${DateTime.now().millisecondsSinceEpoch}.$ext';
    return (bytes: bytes, name: name);
  }

  /// 桌面保存目录：优先 `%USERPROFILE%\Pictures|Videos\TiebaFrosted`，
  /// 拿不到用户目录（服务账号、容器）时退到应用数据目录。
  Future<Directory> desktopSaveDir(String folder) async {
    final home =
        Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        '';
    Directory base;
    if (home.isNotEmpty) {
      base = Directory(p.join(home, folder));
    } else {
      final support = await getApplicationSupportDirectory();
      base = Directory(p.join(support.path, folder));
    }
    final target = Directory(p.join(base.path, desktopFolderName));
    await target.create(recursive: true);
    return target;
  }

  Future<String> saveImageFromUrl(String url) async {
    final payload = await _loadImagePayload(url);
    if (isDesktop) {
      final dir = await desktopSaveDir('Pictures');
      final file = File(p.join(dir.path, payload.name));
      await file.writeAsBytes(payload.bytes, flush: true);
      return file.path;
    }
    return NativeChannels.saveImage(payload.bytes, name: payload.name);
  }

  Future<bool> shareImageFromUrl(String url) async {
    if (isDesktop) {
      throw StateError('桌面版没有系统分享面板，请改用「保存到本地」');
    }
    final payload = await _loadImagePayload(url);
    return NativeChannels.shareImage(payload.bytes, name: payload.name);
  }

  Future<String> saveVideoFromUrl(String url) async {
    final normalized = url.startsWith('//') ? 'https:$url' : url;
    final dir = await getTemporaryDirectory();
    final name = 'tiebafrosted_${DateTime.now().millisecondsSinceEpoch}.mp4';
    final file = File('${dir.path}/$name');
    try {
      await _dio.download(
        normalized,
        file.path,
        options: Options(
          headers: const {
            'User-Agent': 'bdtb for Android 12.64.1.1',
            'Referer': 'https://tieba.baidu.com/',
          },
        ),
      );
      if (isDesktop) {
        final target = await desktopSaveDir('Videos');
        final saved = await file.copy(p.join(target.path, name));
        return saved.path;
      }
      return await NativeChannels.saveVideo(file.path, name: name);
    } finally {
      if (await file.exists()) {
        try {
          await file.delete();
        } on Object {
          // 忽略临时文件清理异常
        }
      }
    }
  }

  /// 保存成功后的提示文案。
  ///
  /// 手机上是「存进相册了」，桌面上没有相册，必须把真实目录告诉用户——
  /// 否则存完不知道文件去哪了。[mobileText] 是手机端原有的说法。
  static String savedMessage(String resultPath, String mobileText) =>
      isDesktop ? '已保存到 ${p.dirname(resultPath)}' : mobileText;

  String _guessExt(String url, {required String defaultExt}) {
    final lower = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    if (lower.endsWith('.png')) return 'png';
    if (lower.endsWith('.webp')) return 'webp';
    if (lower.endsWith('.gif')) return 'gif';
    if (lower.endsWith('.jpeg') || lower.endsWith('.jpg')) return 'jpg';
    return defaultExt;
  }
}
