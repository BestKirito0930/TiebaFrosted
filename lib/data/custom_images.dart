/// 自定义背景图的本地文件管理：选图、复制进 App 私有目录、取色与删除。
///
/// 图片仅保存在本机应用支持目录（`custom/...`），不上传、不写回贴吧。
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'monet_color.dart';

const String _customFolder = 'custom';

Directory? _cachedRootDir;

Future<Directory> _customRootDir() async {
  final cached = _cachedRootDir;
  if (cached != null) return cached;
  final dir = await getApplicationSupportDirectory();
  _cachedRootDir = dir;
  return dir;
}

/// 图片当前是否真的在本机存在（设置里可能残留已被系统清掉的路径）。
bool storedImageExists(String path) =>
    path.isNotEmpty && File(path).existsSync();

/// 把选中的图片复制进 App 私有目录，返回新路径；用户取消选图返回 null。
Future<String?> pickAndStoreImage({
  required String category,
  required String name,
  double maxWidth = 2400,
}) async {
  final picked = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: maxWidth,
  );
  if (picked == null) return null;
  final root = await _customRootDir();
  final folder = Directory(
    '${root.path}${Platform.pathSeparator}$_customFolder'
    '${Platform.pathSeparator}$category',
  );
  await folder.create(recursive: true);
  final target = File(
    '${folder.path}${Platform.pathSeparator}$name'
    '_${DateTime.now().microsecondsSinceEpoch}${_extensionOf(picked.path)}',
  );
  await File(picked.path).copy(target.path);
  return target.path;
}

/// 删除一张由 [pickAndStoreImage] 存进来的图；私有自定义目录外的路径一律不碰。
Future<void> deleteStoredImage(String path) async {
  if (path.isEmpty) return;
  try {
    final root = await _customRootDir();
    final marker =
        '${Platform.pathSeparator}$_customFolder${Platform.pathSeparator}';
    if (!path.startsWith('${root.path}${Platform.pathSeparator}') ||
        !path.contains(marker)) {
      return;
    }
    final file = File(path);
    if (await file.exists()) await file.delete();
  } on Object {
    // 删除失败不影响设置本身，静默即可。
  }
}

/// 从小图里读出主色种子。解码时缩到 64px 宽，色彩统计足够且内存占用小。
///
/// 图片损坏、不是有效图片或取不到像素时返回 0。
Future<int> extractMonetSeedFromFile(String path) async {
  if (!storedImageExists(path)) return 0;
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 64);
    final ui.FrameInfo frame;
    try {
      frame = await codec.getNextFrame();
    } finally {
      codec.dispose();
    }
    final image = frame.image;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return 0;
      final raw = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final pixels = <int>[];
      for (var i = 0; i + 3 < raw.length; i += 4) {
        if (raw[i + 3] < 128) continue;
        pixels.add(
          0xFF000000 | (raw[i] << 16) | (raw[i + 1] << 8) | raw[i + 2],
        );
      }
      return monetSeedArgbFromPixels(pixels);
    } finally {
      image.dispose();
    }
  } on Object {
    return 0;
  }
}

String _extensionOf(String path) {
  final name = path.split(Platform.pathSeparator).last;
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) return '.jpg';
  final ext = name.substring(dot + 1).toLowerCase();
  return switch (ext) {
    'jpg' || 'jpeg' || 'png' || 'webp' || 'gif' || 'bmp' || 'heic' => '.$ext',
    _ => '.jpg',
  };
}
