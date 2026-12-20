import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/emoticons.dart';
import '../../data/draft_meta.dart';
import '../../data/local_db.dart';
import '../../data/repo.dart';
import '../../data/settings.dart';
import '../routes.dart';
import '../widgets/at_mention_picker.dart';
import '../widgets/common.dart';
import '../widgets/emoji_panel.dart';
import '../widgets/glyphs.dart';
import '../widgets/press_scale.dart';

enum ReplyMode { reply, newThread }

/// 回复与发帖编辑器：支持表情面板、最多 9 图上传进度与 SQLite 草稿持久化。
class ReplyPage extends StatefulWidget {
  const ReplyPage({
    super.key,
    required this.mode,
    required this.forumId,
    required this.forumName,
    this.threadId = 0,
    this.quotePostId,
    this.subPostId,
    this.replyUid,
    this.replyUserName,
    this.tbs = '',
  });

  final ReplyMode mode;
  final int forumId;
  final String forumName;
  final int threadId;
  final int? quotePostId;
  final int? subPostId;
  final int? replyUid;
  final String? replyUserName;
  final String tbs;

  @override
  State<ReplyPage> createState() => _ReplyPageState();
}

class _ReplyPageState extends State<ReplyPage> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _content = TextEditingController();
  final List<File> _images = [];
  bool _showEmojis = false;
  bool _submitting = false;
  bool _sendOrigin = false;
  bool _originSeeded = false;
  String _statusText = '';

  String get _draftKey => widget.mode == ReplyMode.newThread
      ? 'thread_${widget.forumId}'
      : 'reply_${widget.threadId}_${widget.quotePostId ?? 0}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_restoreDraft());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_originSeeded) {
      _originSeeded = true;
      try {
        _sendOrigin = context.read<FrostedSettings>().loadOriginImage;
      } on Object {
        _sendOrigin = false;
      }
    }
  }

  @override
  void dispose() {
    _saveDraftSync();
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _restoreDraft() async {
    final draft = await context.read<LocalDb>().getDraft(_draftKey);
    if (!mounted || draft == null) return;
    if (_title.text.isEmpty && draft.title.isNotEmpty) {
      _title.text = draft.title;
    }
    if (_content.text.isEmpty && draft.content.isNotEmpty) {
      _content.text = draft.content;
    }
  }

  void _saveDraftSync() {
    if (_submitting) return;
    final content = _content.text.trim();
    final title = _title.text.trim();
    final db = context.read<LocalDb>();
    if (content.isEmpty && title.isEmpty) {
      unawaited(db.deleteDraft(_draftKey));
    } else {
      unawaited(
        db.saveDraft(
          DraftRecord(
            key: _draftKey,
            title: title,
            content: content,
            extra: DraftMeta(
              kind: widget.mode == ReplyMode.newThread
                  ? DraftKind.newThread
                  : DraftKind.reply,
              forumId: widget.forumId,
              forumName: widget.forumName,
              threadId: widget.threadId,
              quotePostId: widget.quotePostId ?? 0,
              subPostId: widget.subPostId ?? 0,
              replyUid: widget.replyUid ?? 0,
              replyUserName: widget.replyUserName ?? '',
            ).encode(),
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        ),
      );
    }
  }

  Future<void> _pickImages() async {
    if (_images.length >= 9) {
      showFrostedToast(context, '最多选择 9 张图片');
      return;
    }
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage(limit: 9 - _images.length);
    if (picked.isEmpty || !mounted) return;
    setState(() {
      for (final x in picked) {
        if (_images.length < 9) _images.add(File(x.path));
      }
    });
  }

  /// 只读图片头拿真实宽高，不整张解码：上传参数与 `#(pic,...)` 的尺寸都要它。
  Future<({int width, int height})> _imageSize(File file) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes());
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      return (width: descriptor.width, height: descriptor.height);
    } on Object {
      return (width: 1080, height: 1080);
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  void _insertTextAtCursor(String insert) {
    final text = _content.text;
    final sel = _content.selection;
    if (sel.isValid && sel.start >= 0 && sel.end >= 0) {
      final start = sel.start.clamp(0, text.length);
      final end = sel.end.clamp(start, text.length);
      final next = text.replaceRange(start, end, insert);
      _content.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: start + insert.length),
      );
    } else {
      final next = '$text$insert';
      _content.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
  }

  void _insertEmoji(TiebaEmoticon emo) => _insertTextAtCursor(emo.insertText);

  Future<void> _pickAtMention() async {
    final name = await showAtMentionPicker(context);
    if (name == null || name.trim().isEmpty || !mounted) return;
    _insertTextAtCursor('@${name.trim()} ');
  }

  void _moveImage(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _images.length) return;
    Haptics.selectionClick();
    setState(() {
      final item = _images.removeAt(index);
      _images.insert(target, item);
    });
  }

  Future<void> _submit() async {
    final text = _content.text.trim();
    final title = _title.text.trim();
    if (text.isEmpty && _images.isEmpty) {
      showFrostedToast(context, '请输入内容或选择图片');
      return;
    }
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _statusText = '准备发送...';
    });

    try {
      final repo = context.read<TiebaRepo>();
      final buffer = StringBuffer(text);

      for (var i = 0; i < _images.length; i++) {
        if (mounted) {
          setState(() => _statusText = '上传图片 ${i + 1}/${_images.length}...');
        }
        final size = await _imageSize(_images[i]);
        final uploaded = await repo.uploadImage(
          file: _images[i],
          forumName: widget.forumName,
          width: size.width,
          height: size.height,
          saveOrigin: _sendOrigin,
          onProgress: (p) {
            if (mounted) {
              setState(
                () => _statusText =
                    '上传图片 ${i + 1}/${_images.length} (${(p * 100).round()}%)',
              );
            }
          },
        );
        if (buffer.isNotEmpty) buffer.write('\n');
        buffer.write(uploaded.insertTag);
      }

      if (mounted) setState(() => _statusText = '提交中...');
      if (widget.mode == ReplyMode.newThread) {
        await repo.createThread(
          forumId: widget.forumId,
          forumName: widget.forumName,
          title: title,
          content: buffer.toString(),
          tbsOverride: widget.tbs,
        );
      } else {
        await repo.reply(
          forumId: widget.forumId,
          forumName: widget.forumName,
          threadId: widget.threadId,
          content: buffer.toString(),
          quotePostId: widget.quotePostId,
          subPostId: widget.subPostId,
          replyUid: widget.replyUid,
          tbsOverride: widget.tbs,
        );
      }

      if (!mounted) return;
      await context.read<LocalDb>().deleteDraft(_draftKey);
      if (!mounted) return;
      showFrostedToast(
        context,
        widget.mode == ReplyMode.newThread ? '发帖成功' : '回复成功',
      );
      Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _statusText = '';
      });
      // 正文还在草稿里，登录态问题直接给一个去登录的入口，回来重发即可。
      await handleWriteFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final isThread = widget.mode == ReplyMode.newThread;
    final pageTitle = isThread
        ? '发帖到 ${widget.forumName}吧'
        : (widget.replyUserName != null && widget.replyUserName!.isNotEmpty
              ? '回复 ${widget.replyUserName}'
              : '回复帖子');
    final bottom = MediaQuery.paddingOf(context).bottom;

    return FrostedPage(
      title: pageTitle,
      resizeToAvoidBottomInset: true,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: FilledButton(
            onPressed: _submitting ? null : _submit,
            child: Text(_submitting ? '发送中' : '发送'),
          ),
        ),
      ],
      foot: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FrostedBlurBar(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                10,
                6,
                14,
                _showEmojis ? 6 : bottom + 6,
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _submitting
                        ? null
                        : () => setState(() => _showEmojis = !_showEmojis),
                    tooltip: '表情',
                    icon: GlyphIcon(
                      FrostedGlyphs.emoji,
                      size: 22,
                      color: _showEmojis ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                  IconButton(
                    onPressed: _submitting ? null : _pickImages,
                    tooltip: '添加图片',
                    icon: const GlyphIcon(FrostedGlyphs.image, size: 22),
                  ),
                  IconButton(
                    onPressed: _submitting
                        ? null
                        : () => unawaited(_pickAtMention()),
                    tooltip: '@提及吧友',
                    icon: const GlyphIcon(FrostedGlyphs.at, size: 21),
                  ),
                  if (_images.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    PressScale(
                      scale: 0.94,
                      child: FrostedTapSurface(
                        onPressed: _submitting
                            ? null
                            : () => setState(() => _sendOrigin = !_sendOrigin),
                        pill: true,
                        fill: _sendOrigin
                            ? scheme.primary.withValues(alpha: 0.14)
                            : SurfaceLevel.card.colorOf(scheme),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          child: Text(
                            _sendOrigin ? '原图 ✓' : '原图',
                            style: AppTextStyle.caption2.of(context).copyWith(
                              color: _sendOrigin
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (_statusText.isNotEmpty)
                    Text(
                      _statusText,
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.primary),
                    )
                  else
                    Text(
                      '${_images.length}/9 图',
                      style: AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: context.disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _showEmojis
                ? TiebaEmojiPanel(
                    height: 220,
                    bottomPadding: bottom,
                    onSelect: _insertEmoji,
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          14,
          pageTopInset(context) + 8,
          14,
          bottom + 120,
        ),
        children: [
          if (isThread) ...[
            FrostedCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: TextField(
                controller: _title,
                decoration: const InputDecoration(hintText: '标题（可选）'),
              ),
            ),
            const SizedBox(height: 10),
          ],
          FrostedCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: TextField(
              controller: _content,
              autofocus: !isThread,
              minLines: 6,
              maxLines: 14,
              decoration: InputDecoration(
                hintText: isThread ? '正文内容...' : '文明发言，友善交流...',
              ),
            ),
          ),
          if (_images.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < _images.length; i++)
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(context.corner(AppCorner.sm + 4)),
                        child: Image.file(
                          _images[i],
                          width: 88,
                          height: 88,
                          cacheWidth:
                              (88 *
                                      (MediaQuery.maybeDevicePixelRatioOf(
                                            context,
                                          ) ??
                                          2.0))
                                  .round(),
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: GestureDetector(
                          onTap: () => setState(() => _images.removeAt(i)),
                          child: Container(
                            width: 22,
                            height: 22,
                            alignment: Alignment.center,
                            decoration: const ShapeDecoration(
                              color: Color(0x99000000),
                              shape: AppShape.full,
                            ),
                            child: const GlyphIcon(
                              FrostedGlyphs.delete,
                              size: 13,
                              color: Color(0xFFFFFFFF),
                            ),
                          ),
                        ),
                      ),
                      if (_images.length > 1)
                        Positioned(
                          left: 4,
                          right: 4,
                          bottom: 4,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              if (i > 0)
                                GestureDetector(
                                  onTap: () => _moveImage(i, -1),
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    alignment: Alignment.center,
                                    decoration: const ShapeDecoration(
                                      color: Color(0x99000000),
                                      shape: AppShape.full,
                                    ),
                                    child: const GlyphIcon(
                                      Glyphs.chevronBack,
                                      size: 13,
                                      color: Color(0xFFFFFFFF),
                                    ),
                                  ),
                                )
                              else
                                const SizedBox(width: 22),
                              if (i < _images.length - 1)
                                GestureDetector(
                                  onTap: () => _moveImage(i, 1),
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    alignment: Alignment.center,
                                    decoration: const ShapeDecoration(
                                      color: Color(0x99000000),
                                      shape: AppShape.full,
                                    ),
                                    child: const GlyphIcon(
                                      Glyphs.chevronForward,
                                      size: 13,
                                      color: Color(0xFFFFFFFF),
                                    ),
                                  ),
                                )
                              else
                                const SizedBox(width: 22),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
