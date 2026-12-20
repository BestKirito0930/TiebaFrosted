import 'dart:convert';

import 'local_db.dart';

/// 草稿来源分类。
enum DraftKind {
  newThread('发帖'),
  reply('回帖'),
  privateMessage('私信');

  const DraftKind(this.label);

  final String label;

  static DraftKind? byName(String? name) {
    for (final k in values) {
      if (k.name == name) return k;
    }
    return null;
  }
}

/// 存在 `DraftRecord.extra` 中的结构化来源信息，供草稿箱展示和一键续写。
class DraftMeta {
  const DraftMeta({
    required this.kind,
    this.forumId = 0,
    this.forumName = '',
    this.threadId = 0,
    this.threadTitle = '',
    this.quotePostId = 0,
    this.quoteFloor = 0,
    this.subPostId = 0,
    this.replyUid = 0,
    this.replyUserName = '',
    this.peerUid = 0,
    this.peerName = '',
    this.peerPortrait = '',
  });

  final DraftKind kind;
  final int forumId;
  final String forumName;
  final int threadId;
  final String threadTitle;
  final int quotePostId;
  final int quoteFloor;
  final int subPostId;
  final int replyUid;
  final String replyUserName;
  final int peerUid;
  final String peerName;
  final String peerPortrait;

  String encode() => jsonEncode({
    'kind': kind.name,
    if (forumId > 0) 'forumId': forumId,
    if (forumName.isNotEmpty) 'forumName': forumName,
    if (threadId > 0) 'threadId': threadId,
    if (threadTitle.isNotEmpty) 'threadTitle': threadTitle,
    if (quotePostId > 0) 'quotePostId': quotePostId,
    if (quoteFloor > 0) 'quoteFloor': quoteFloor,
    if (subPostId > 0) 'subPostId': subPostId,
    if (replyUid > 0) 'replyUid': replyUid,
    if (replyUserName.isNotEmpty) 'replyUserName': replyUserName,
    if (peerUid > 0) 'peerUid': peerUid,
    if (peerName.isNotEmpty) 'peerName': peerName,
    if (peerPortrait.isNotEmpty) 'peerPortrait': peerPortrait,
  });

  /// 解析草稿元信息；旧版本没有 `extra` 时从 `draft.key` 反推出类型与 ID。
  static DraftMeta parse(DraftRecord record) {
    if (record.extra.trim().startsWith('{')) {
      try {
        final raw = jsonDecode(record.extra);
        if (raw is Map) {
          final kind = DraftKind.byName(raw['kind']?.toString());
          if (kind != null) {
            int asInt(String k) {
              final v = raw[k];
              if (v is num) return v.toInt();
              return int.tryParse('${v ?? ''}') ?? 0;
            }

            String asStr(String k) => (raw[k] ?? '').toString().trim();
            return DraftMeta(
              kind: kind,
              forumId: asInt('forumId'),
              forumName: asStr('forumName'),
              threadId: asInt('threadId'),
              threadTitle: asStr('threadTitle'),
              quotePostId: asInt('quotePostId'),
              quoteFloor: asInt('quoteFloor'),
              subPostId: asInt('subPostId'),
              replyUid: asInt('replyUid'),
              replyUserName: asStr('replyUserName'),
              peerUid: asInt('peerUid'),
              peerName: asStr('peerName'),
              peerPortrait: asStr('peerPortrait'),
            );
          }
        }
      } on Object {
        // 回退到按 draft_key 解析
      }
    }

    final key = record.key;
    if (key.startsWith('thread_')) {
      final fid = int.tryParse(key.substring('thread_'.length)) ?? 0;
      return DraftMeta(kind: DraftKind.newThread, forumId: fid);
    }
    if (key.startsWith('dm_')) {
      final parts = key.split('_');
      final peer = parts.length >= 3 ? (int.tryParse(parts.last) ?? 0) : 0;
      return DraftMeta(kind: DraftKind.privateMessage, peerUid: peer);
    }
    if (key.startsWith('reply_')) {
      final parts = key.split('_');
      return DraftMeta(
        kind: DraftKind.reply,
        threadId: parts.length >= 2 ? (int.tryParse(parts[1]) ?? 0) : 0,
        quotePostId: parts.length >= 3 ? (int.tryParse(parts[2]) ?? 0) : 0,
        subPostId: parts.length >= 4 ? (int.tryParse(parts[3]) ?? 0) : 0,
      );
    }
    return const DraftMeta(kind: DraftKind.reply);
  }

  /// 给草稿列表卡片展示的来源标题。
  String targetLabel(DraftRecord record) {
    switch (kind) {
      case DraftKind.newThread:
        final where = forumName.isNotEmpty
            ? '$forumName吧'
            : (forumId > 0 ? '贴吧 #$forumId' : '新帖');
        return record.title.isNotEmpty
            ? '$where · ${record.title}'
            : '$where · 发新帖';
      case DraftKind.reply:
        final base = threadTitle.isNotEmpty
            ? threadTitle
            : (forumName.isNotEmpty
                  ? '$forumName吧 · 帖子 #$threadId'
                  : (threadId > 0 ? '帖子 #$threadId' : '回复草稿'));
        if (replyUserName.isNotEmpty) {
          final fl = quoteFloor > 0 ? '$quoteFloor楼 ' : '';
          return '回复 $fl$replyUserName · $base';
        }
        return base;
      case DraftKind.privateMessage:
        return peerName.isNotEmpty
            ? '私信 · $peerName'
            : (peerUid > 0 ? '私信 · UID $peerUid' : '私信草稿');
    }
  }
}
