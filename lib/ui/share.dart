import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/native_channels.dart';
import 'widgets/common.dart';

/// 把一段文本交给系统分享面板。
///
/// Windows / Linux / macOS 没有系统分享面板（`frosted/share` 通道是 Android
/// 的 `ACTION_SEND`），失败时退化成「复制到剪贴板」并明确告诉用户，
/// 比什么都不发生强。
Future<void> shareOrCopyText(
  BuildContext context,
  String text, {
  String? subject,
}) async {
  final shared = await NativeChannels.shareText(text, subject: subject);
  if (shared) return;
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  showFrostedToast(context, '已复制到剪贴板');
}
