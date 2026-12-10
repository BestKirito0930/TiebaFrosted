import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../../core/emoticons.dart';
import '../../core/platform.dart';
import '../../data/local_db.dart';
import '../../data/repo.dart';
import '../routes.dart';
import 'common.dart';
import 'frosted_half_sheet.dart';
import 'glyphs.dart';
import 'press_scale.dart';
import 'remote_image.dart';

/// 按贴吧协议整理最终提交正文：回复指定楼中楼评论时自动补齐「回复 昵称 :」前缀。
String formatReplySubmitContent({
  required String text,
  required bool isSubPostTarget,
  String? replyUserName,
}) {
  final trimmed = text.trim();
  if (!isSubPostTarget || trimmed.isEmpty) return trimmed;
  final target = replyUserName?.trim() ?? '';
  if (target.isEmpty) return trimmed;
  final prefix = '回复 $target :';
  if (trimmed.startsWith(prefix)) return trimmed;
  return '$prefix$trimmed';
}

/// 评论回复 / 帖子回复半屏弹出编辑器。
///
/// 承接：
/// - 帖子回复（`quotePostId == null`）
/// - 楼层评论回复（`quotePostId != null && subPostId == null`）
/// - 楼中楼回复（`quotePostId != null && subPostId != null`）
///
/// 支持表情面板非线性展开、最多 9 图上传进度、SQLite 草稿持久化、
/// 桌面端 Ctrl+Enter 快捷发送，以及配合 [FrostedHalfSheetRoute] 的拖拽展开与下滑收起。
class ReplySheet extends StatefulWidget {
  const ReplySheet({
    super.key,
    required this.forumId,
    required this.forumName,
    required this.threadId,
    this.quotePostId,
    this.quoteFloor,
    this.quotePreview,
    this.subPostId,
    this.replyUid,
    this.replyUserName,
    this.tbs = '',
    this.autoFocus = true,
  });

  final int forumId;
  final String forumName;
  final int threadId;
  final int? quotePostId;
  final int? quoteFloor;
  final String? quotePreview;
  final int? subPostId;
  final int? replyUid;
  final String? replyUserName;
  final String tbs;
  final bool autoFocus;

  @override
  State<ReplySheet> createState() => _ReplySheetState();
}

class _ReplySheetState extends State<ReplySheet>
    with SingleTickerProviderStateMixin {
  final TextEditingController _content = TextEditingController();
  final FocusNode _contentFocus = FocusNode();
  final List<File> _images = [];

  late final AnimationController _emojiController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 200),
  );
  late final CurvedAnimation _emojiCurve = CurvedAnimation(
    parent: _emojiController,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  LocalDb? _db;
  Animation<double>? _routeAnim;
  bool _focusRequested = false;
  bool _showEmojis = false;
  bool _submitting = false;
  bool _submitted = false;
  bool _hasText = false;
  String _statusText = '';

  bool get _isSubPostTarget => widget.subPostId != null && widget.subPostId! > 0;

  bool get _canSend => !_submitting && (_hasText || _images.isNotEmpty);

  String get _draftKey {
    final postPart = widget.quotePostId ?? 0;
    final subPart = widget.subPostId ?? 0;
    if (subPart > 0) {
      return 'reply_${widget.threadId}_${postPart}_$subPart';
    }
    return 'reply_${widget.threadId}_$postPart';
  }

  @override
  void initState() {
    super.initState();
    _content.addListener(_onTextChanged);
    _contentFocus.addListener(_onFocusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_restoreDraft());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _db = context.read<LocalDb>();
    final nextAnim = HalfSheetScope.maybeOf(context)?.routeAnimation;
    if (!identical(nextAnim, _routeAnim)) {
      _routeAnim?.removeListener(_maybeAutoFocus);
      _routeAnim = nextAnim;
      _routeAnim?.addListener(_maybeAutoFocus);
    }
    _maybeAutoFocus();
  }

  @override
  void dispose() {
    _routeAnim?.removeListener(_maybeAutoFocus);
    _content.removeListener(_onTextChanged);
    _contentFocus.removeListener(_onFocusChanged);
    _saveDraftSync();
    _emojiCurve.dispose();
    _emojiController.dispose();
    _contentFocus.dispose();
    _content.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final next = _content.text.trim().isNotEmpty;
    if (next != _hasText) {
      setState(() => _hasText = next);
    }
  }

  void _onFocusChanged() {
    if (_contentFocus.hasFocus && _showEmojis && !frostedIsDesktop) {
      _setEmojis(false, focusAfterClose: false);
    }
  }

  /// 等半屏弹簧进场越过 65%（或动画关闭时立刻）再拉起输入法，避免第 0 帧与进场弹簧互抢掉帧。
  void _maybeAutoFocus() {
    if (!widget.autoFocus || _focusRequested || _showEmojis || !mounted) return;
    final anim = _routeAnim;
    final disabled = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final ready =
        disabled ||
        anim == null ||
        anim.isCompleted ||
        (anim.status == AnimationStatus.forward && anim.value >= 0.65);
    if (!ready) return;
    _focusRequested = true;
    _routeAnim?.removeListener(_maybeAutoFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _showEmojis) return;
      final status = _routeAnim?.status;
      if (status == AnimationStatus.reverse ||
          status == AnimationStatus.dismissed) {
        return;
      }
      _contentFocus.requestFocus();
    });
  }

  Future<void> _restoreDraft() async {
    final db = _db;
    if (db == null) return;
    final draft = await db.getDraft(_draftKey);
    if (!mounted || draft == null) return;
    if (_content.text.isEmpty && draft.content.isNotEmpty) {
      _content.value = TextEditingValue(
        text: draft.content,
        selection: TextSelection.collapsed(offset: draft.content.length),
      );
    }
  }

  void _saveDraftSync() {
    if (_submitting || _submitted) return;
    final db = _db;
    if (db == null) return;
    final content = _content.text.trim();
    if (content.isEmpty) {
      unawaited(db.deleteDraft(_draftKey));
    } else {
      unawaited(
        db.saveDraft(
          DraftRecord(
            key: _draftKey,
            title: '',
            content: content,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        ),
      );
    }
  }

  void _setEmojis(bool show, {bool focusAfterClose = true}) {
    if (_showEmojis == show) return;
    final disabled = context.disableAnimations;
    setState(() => _showEmojis = show);
    if (show) {
      if (!frostedIsDesktop) {
        _contentFocus.unfocus();
      }
      if (disabled) {
        _emojiController.value = 1.0;
      } else {
        _emojiController.forward();
      }
    } else {
      if (disabled) {
        _emojiController.value = 0.0;
      } else {
        _emojiController.reverse();
      }
      if (focusAfterClose && !frostedIsDesktop) {
        _contentFocus.requestFocus();
      }
    }
  }

  void _toggleEmojis() {
    Haptics.selectionClick();
    _setEmojis(!_showEmojis);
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

  void _insertEmoji(TiebaEmoticon emo) {
    Haptics.selectionClick();
    final text = _content.text;
    final sel = _content.selection;
    final insert = emo.insertText;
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

  Future<void> _submit() async {
    final text = _content.text.trim();
    if (text.isEmpty && _images.isEmpty) {
      showFrostedToast(context, '请输入内容或选择图片');
      return;
    }
    if (_submitting) return;
    Haptics.lightImpact();
    setState(() {
      _submitting = true;
      _statusText = '准备发送...';
    });

    try {
      final repo = context.read<TiebaRepo>();
      final formattedText = formatReplySubmitContent(
        text: text,
        isSubPostTarget: _isSubPostTarget,
        replyUserName: widget.replyUserName,
      );
      final buffer = StringBuffer(formattedText);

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

      if (!mounted) return;
      _submitted = true;
      await _db?.deleteDraft(_draftKey);
      if (!mounted) return;
      showFrostedToast(context, '回复成功');
      final sheet = HalfSheetScope.maybeOf(context);
      if (sheet != null) {
        sheet.dismiss(true);
      } else {
        Navigator.of(context).pop(true);
      }
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _statusText = '';
      });
      await handleWriteFailure(context, e);
    }
  }

  String get _title {
    final name = widget.replyUserName?.trim() ?? '';
    if (name.isNotEmpty) return '回复 $name';
    final floor = widget.quoteFloor ?? 0;
    if (floor > 0) return '回复 $floor楼';
    return '回复帖子';
  }

  String get _subtitle {
    final parts = <String>[];
    final floor = widget.quoteFloor ?? 0;
    if (floor > 0 && (widget.replyUserName?.trim().isNotEmpty ?? false)) {
      parts.add('$floor楼');
    }
    if (widget.forumName.trim().isNotEmpty) {
      parts.add('${widget.forumName.trim()}吧');
    }
    return parts.join(' · ');
  }

  String get _hintText {
    final name = widget.replyUserName?.trim() ?? '';
    if (name.isNotEmpty) return '回复 $name...';
    final floor = widget.quoteFloor ?? 0;
    if (floor > 0) return '回复 $floor楼...';
    return '文明发言，友善交流...';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final sheet = HalfSheetScope.maybeOf(context);
    final disabled = context.disableAnimations;

    final inputFill = isDark
        ? SurfaceLevel.card.colorOf(scheme)
        : SurfaceLevel.page.colorOf(scheme);
    final quotePreview = widget.quotePreview?.trim() ?? '';

    return LayoutBuilder(
      builder: (context, constraints) {
        // 表情面板高度根据当前半屏高度自适应，横屏或小屏时确保输入框始终留有充足余量。
        final emojiHeight = (constraints.maxHeight * 0.44)
            .clamp(math.min(120.0, constraints.maxHeight * 0.44), 220.0)
            .toDouble();

        return Column(
          children: [
            const FrostedHalfSheetHandle(),
            FrostedHalfSheetDragArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 12, 8),
                child: Row(
                  children: [
                    PressScale(
                      scale: 0.9,
                      child: IconButton(
                        key: const ValueKey('reply-sheet-close'),
                        onPressed: _submitting
                            ? null
                            : () => sheet != null
                                ? sheet.dismiss()
                                : Navigator.of(context).maybePop(),
                        tooltip: '关闭',
                        icon: const GlyphIcon(Glyphs.close, size: 19),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.headline
                                .of(context)
                                .copyWith(
                                  color: scheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          if (_subtitle.isNotEmpty)
                            Text(
                              _subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyle.caption2
                                  .of(context)
                                  .copyWith(color: scheme.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                    if (sheet != null)
                      ValueListenableBuilder<bool>(
                        valueListenable: sheet.expandedListenable,
                        builder: (context, expanded, _) => PressScale(
                          scale: 0.9,
                          child: IconButton(
                            key: const ValueKey('reply-sheet-expand'),
                            onPressed: _submitting
                                ? null
                                : () {
                                    Haptics.selectionClick();
                                    sheet.toggleExpand();
                                  },
                            tooltip: expanded ? '收起半屏' : '展开编辑',
                            icon: AnimatedRotation(
                              turns: expanded ? 0.0 : 0.5,
                              duration: disabled
                                  ? Duration.zero
                                  : const Duration(milliseconds: 240),
                              curve: Curves.easeOutCubic,
                              child: GlyphIcon(
                                Glyphs.chevronDown,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 4),
                    _SendPillButton(
                      enabled: _canSend,
                      submitting: _submitting,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
            ),
            if (quotePreview.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: ShapeDecoration(
                    color: inputFill.withValues(alpha: isDark ? 0.72 : 0.9),
                    shape: AppShape.md,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 3,
                        height: 16,
                        decoration: ShapeDecoration(
                          color: scheme.primary.withValues(alpha: 0.75),
                          shape: AppShape.full,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          quotePreview.replaceAll(RegExp(r'\s+'), ' '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption1
                              .of(context)
                              .copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Container(
                  width: double.infinity,
                  decoration: ShapeDecoration(
                    color: inputFill,
                    shape: AppShape.lg,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(context.corner(AppCorner.lg)),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      child: CallbackShortcuts(
                        bindings: {
                          const SingleActivator(
                            LogicalKeyboardKey.enter,
                            control: true,
                          ): () {
                            if (_canSend) unawaited(_submit());
                          },
                          const SingleActivator(
                            LogicalKeyboardKey.enter,
                            meta: true,
                          ): () {
                            if (_canSend) unawaited(_submit());
                          },
                        },
                        child: TextField(
                          key: const ValueKey('reply-sheet-input'),
                          controller: _content,
                          focusNode: _contentFocus,
                          minLines: 4,
                          maxLines: null,
                          decoration: InputDecoration.collapsed(
                            hintText: _hintText,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedSize(
              duration: disabled
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _images.isEmpty
                  ? const SizedBox(width: double.infinity)
                  : SizedBox(
                      height: 82,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
                        itemCount: _images.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, idx) => _ReplyImageThumb(
                          key: ValueKey(_images[idx].path),
                          file: _images[idx],
                          disabled: disabled,
                          onRemove: _submitting
                              ? null
                              : () => setState(() => _images.removeAt(idx)),
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.35),
                    width: 0.5,
                  ),
                ),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  10,
                  6,
                  14,
                  _showEmojis ? 6 : bottom + 8,
                ),
                child: Row(
                  children: [
                    PressScale(
                      scale: 0.9,
                      child: FrostedTapSurface(
                        key: const ValueKey('reply-sheet-emoji-toggle'),
                        onPressed: _submitting ? null : _toggleEmojis,
                        pill: true,
                        fill: _showEmojis
                            ? scheme.primary.withValues(alpha: 0.14)
                            : const Color(0x00000000),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: GlyphIcon(
                            FrostedGlyphs.emoji,
                            size: 22,
                            color: _showEmojis
                                ? scheme.primary
                                : scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    PressScale(
                      scale: 0.9,
                      child: FrostedTapSurface(
                        key: const ValueKey('reply-sheet-image-pick'),
                        onPressed: _submitting ? null : _pickImages,
                        pill: true,
                        fill: _images.isNotEmpty
                            ? scheme.primary.withValues(alpha: 0.1)
                            : const Color(0x00000000),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: GlyphIcon(
                            FrostedGlyphs.image,
                            size: 22,
                            color: _images.isNotEmpty
                                ? scheme.primary
                                : scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (_statusText.isNotEmpty) ...[
                      const ActivityIndicator(size: 13),
                      const SizedBox(width: 6),
                      Text(
                        _statusText,
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: scheme.primary),
                      ),
                    ] else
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
            AnimatedBuilder(
              animation: _emojiController,
              builder: (context, _) {
                if (_emojiController.isDismissed) {
                  return const SizedBox.shrink();
                }
                return SizeTransition(
                  sizeFactor: _emojiCurve,
                  alignment: Alignment.topCenter,
                  child: FadeTransition(
                    opacity: _emojiCurve,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.08),
                        end: Offset.zero,
                      ).animate(_emojiCurve),
                      child: Container(
                        key: const ValueKey('reply-sheet-emoji-panel'),
                        height: emojiHeight + bottom,
                        color: inputFill,
                        padding: EdgeInsets.fromLTRB(12, 10, 12, bottom + 10),
                        child: LayoutBuilder(
                          builder: (context, panelConstraints) {
                            final columns = gridColumnsFor(
                              panelConstraints.maxWidth,
                              minTile: 44,
                              max: 10,
                            );
                            return GridView.builder(
                              padding: EdgeInsets.zero,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    mainAxisSpacing: 8,
                                    crossAxisSpacing: 8,
                                  ),
                              itemCount: TiebaEmoticons.all.length,
                              itemBuilder: (context, idx) {
                                final emo = TiebaEmoticons.all[idx];
                                return PressScale(
                                  scale: 0.88,
                                  child: FrostedTapSurface(
                                    onPressed: () => _insertEmoji(emo),
                                    radius: context.corner(AppCorner.sm),
                                    child: Center(
                                      child: RemoteImage(
                                        url: emo.imageUrl,
                                        width: 28,
                                        height: 28,
                                        cacheWidth: 160,
                                        fit: BoxFit.contain,
                                        transparentPlaceholder: true,
                                        fadeIn: false,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

/// 发送胶囊按钮：空态与可发送态之间做平滑非线形配色与微缩放过渡。
class _SendPillButton extends StatelessWidget {
  const _SendPillButton({
    required this.enabled,
    required this.submitting,
    required this.onPressed,
  });

  final bool enabled;
  final bool submitting;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final disabled = context.disableAnimations;
    final active = enabled || submitting;

    final bg = active
        ? scheme.primary
        : scheme.surfaceContainerHighest;
    final fg = active
        ? scheme.onPrimary
        : scheme.onSurfaceVariant.withValues(alpha: 0.72);

    return PressScale(
      scale: 0.93,
      enabled: enabled,
      child: GestureDetector(
        key: const ValueKey('reply-sheet-send'),
        behavior: HitTestBehavior.opaque,
        onTap: submitting ? null : onPressed,
        child: AnimatedScale(
          scale: enabled ? 1.0 : 0.97,
          duration: disabled
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: disabled
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
            decoration: ShapeDecoration(color: bg, shape: AppShape.full),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (submitting) ...[
                  ActivityIndicator(size: 13, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(
                  submitting ? '发送中' : '发送',
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: fg, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 附件缩略图：带轻柔非线形弹入动效与右上角移除按钮。
class _ReplyImageThumb extends StatelessWidget {
  const _ReplyImageThumb({
    super.key,
    required this.file,
    required this.disabled,
    required this.onRemove,
  });

  final File file;
  final bool disabled;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final thumb = Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(context.corner(AppCorner.sm + 4)),
          child: Image.file(
            file,
            width: 70,
            height: 70,
            cacheWidth:
                (70 * (MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0))
                    .round(),
            fit: BoxFit.cover,
          ),
        ),
        Positioned(
          top: 3,
          right: 3,
          child: GestureDetector(
            onTap: onRemove,
            child: Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: const ShapeDecoration(
                color: Color(0x99000000),
                shape: AppShape.full,
              ),
              child: const GlyphIcon(
                FrostedGlyphs.delete,
                size: 12,
                color: Color(0xFFFFFFFF),
              ),
            ),
          ),
        ),
      ],
    );

    if (disabled) return thumb;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.72, end: 1.0),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) => Transform.scale(
        scale: scale,
        child: Opacity(opacity: scale.clamp(0.0, 1.0), child: child),
      ),
      child: thumb,
    );
  }
}
