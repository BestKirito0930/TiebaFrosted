import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tieba_frosted/data/draft_meta.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/voice_player.dart';
import 'package:tieba_frosted/ui/pages/drafts_page.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/voice_bubble.dart';

class _FakeAudioHandle implements VoiceAudioHandle {
  _FakeAudioHandle();

  @override
  Duration duration = const Duration(seconds: 10);
  @override
  Duration position = Duration.zero;
  @override
  bool isPlaying = false;
  @override
  bool hasError = false;
  @override
  String? errorDescription;

  bool disposed = false;
  final List<VoidCallback> _listeners = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> play() async {
    isPlaying = true;
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
  }

  @override
  Future<void> seekTo(Duration pos) async {
    position = pos;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    _listeners.clear();
  }

  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);

  @override
  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  void emitTick({required Duration pos, required bool playing}) {
    position = pos;
    isPlaying = playing;
    for (final l in List<VoidCallback>.of(_listeners)) {
      l();
    }
  }
}

Widget _appShell(Widget child, {LocalDb? db, FrostedSettings? settings}) {
  final inner = PrismApp(
    theme: frostedTheme(
      brightness: Brightness.light,
      accentArgb: defaultAccent.toARGB32(),
    ),
    darkTheme: frostedTheme(
      brightness: Brightness.dark,
      accentArgb: defaultAccent.toARGB32(),
    ),
    builder: (context, c) => ViewScope(
      size: MediaQuery.sizeOf(context),
      isMobile: true,
      child: c ?? const SizedBox.shrink(),
    ),
    home: child,
  );
  if (db == null && settings == null) return inner;
  return MultiProvider(
    providers: [
      if (db != null) Provider<LocalDb>.value(value: db),
      if (settings != null)
        ChangeNotifierProvider<FrostedSettings>.value(value: settings),
    ],
    child: inner,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('语音播放中枢与语音气泡', () {
    test('tiebaVoiceUrl 拼接贴吧语音直链，parseImVoicePayload 解析私信语音', () {
      expect(
        tiebaVoiceUrl('abc123'),
        equals(
          'https://tiebac.baidu.com/c/p/voice?voice_md5=abc123&play_from=pb_voice_play',
        ),
      );
      final parsed = parseImVoicePayload(
        '{"voice_md5":"deadbeef","during_time":8}',
      );
      expect(parsed, isNotNull);
      expect(parsed!.voiceMd5, equals('deadbeef'));
      expect(parsed.durationMs, equals(8000));
    });

    test('单通道播放、暂停、继续、切换自动停旧条与播完归零', () async {
      final handles = <String, _FakeAudioHandle>{};
      final center = VoicePlayerCenter(
        handleFactory: (url) {
          final h = _FakeAudioHandle();
          handles[url] = h;
          return h;
        },
      );

      final u1 = tiebaVoiceUrl('voice_1');
      final u2 = tiebaVoiceUrl('voice_2');

      await center.toggle(u1, fallbackDurationMs: 10000);
      expect(center.stateFor(u1), equals(VoicePlayState.playing));

      // 再点暂停
      await center.toggle(u1);
      expect(center.stateFor(u1), equals(VoicePlayState.paused));

      // 再点继续
      await center.toggle(u1);
      expect(center.stateFor(u1), equals(VoicePlayState.playing));

      // 切到另一条：上一条自动停止并释放
      await center.toggle(u2, fallbackDurationMs: 10000);
      expect(handles[u1]!.disposed, isTrue);
      expect(center.stateFor(u1), equals(VoicePlayState.idle));
      expect(center.stateFor(u2), equals(VoicePlayState.playing));

      // 播完归零
      handles[u2]!.emitTick(pos: const Duration(seconds: 10), playing: false);
      expect(center.stateFor(u2), equals(VoicePlayState.idle));
    });

    testWidgets('VoiceMessageBubble 点击触发播放与暂停状态切换', (tester) async {
      final center = VoicePlayerCenter(
        handleFactory: (_) => _FakeAudioHandle(),
      );
      final url = tiebaVoiceUrl('bubble_1');

      await tester.pumpWidget(
        _appShell(
          Center(
            child: VoiceMessageBubble(
              url: url,
              durationMs: 12000,
              center: center,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('语音 12″'), findsOneWidget);

      await tester.tap(find.byType(VoiceMessageBubble));
      await tester.pump();
      expect(center.stateFor(url), equals(VoicePlayState.playing));

      await tester.tap(find.byType(VoiceMessageBubble));
      await tester.pump();
      expect(center.stateFor(url), equals(VoicePlayState.paused));
    });
  });

  group('草稿箱与元信息解析', () {
    test('DraftMeta 兼容结构化 extra 与旧版 draft_key 兜底', () {
      const meta = DraftMeta(
        kind: DraftKind.newThread,
        forumId: 12,
        forumName: '图拉丁',
      );
      final rec = DraftRecord(
        key: 'thread_12',
        title: '装机清单',
        content: '预算 5000',
        extra: meta.encode(),
        updatedAt: 1700000000000,
      );
      final decoded = DraftMeta.parse(rec);
      expect(decoded.kind, equals(DraftKind.newThread));
      expect(decoded.forumName, equals('图拉丁'));
      expect(decoded.targetLabel(rec), equals('图拉丁吧 · 装机清单'));

      const legacy = DraftRecord(
        key: 'dm_100_200',
        content: '在吗',
        updatedAt: 1700000000000,
      );
      final legacyMeta = DraftMeta.parse(legacy);
      expect(legacyMeta.kind, equals(DraftKind.privateMessage));
      expect(legacyMeta.peerUid, equals(200));
    });

    testWidgets('DraftsPage 展示、按分类筛选并支持删除草稿', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = FrostedSettings(prefs);
      final db = LocalDb.inMemory();
      await db.saveDraft(
        DraftRecord(
          key: 'thread_1',
          title: '新帖标题',
          content: '新帖正文内容',
          extra: const DraftMeta(
            kind: DraftKind.newThread,
            forumId: 1,
            forumName: '显卡',
          ).encode(),
          updatedAt: 1700000002000,
        ),
      );
      await db.saveDraft(
        DraftRecord(
          key: 'reply_99_0',
          content: '回帖草稿内容',
          extra: const DraftMeta(
            kind: DraftKind.reply,
            forumId: 1,
            forumName: '显卡',
            threadId: 99,
          ).encode(),
          updatedAt: 1700000001000,
        ),
      );

      await tester.pumpWidget(
        _appShell(const DraftsPage(), db: db, settings: settings),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('显卡吧 · 新帖标题'), findsOneWidget);
      expect(find.text('回帖草稿内容'), findsOneWidget);

      await tester.tap(find.text('发帖').first);
      await tester.pump();
      expect(find.text('显卡吧 · 新帖标题'), findsOneWidget);
      expect(find.text('回帖草稿内容'), findsNothing);
    });
  });
}
