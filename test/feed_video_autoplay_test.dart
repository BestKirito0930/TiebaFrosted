import 'package:flutter/material.dart' as material;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/data/models.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/widgets/inline_video.dart';
import 'package:tieba_frosted/ui/widgets/thread_card.dart';

class _FakeInlineHandle implements InlineVideoHandle {
  _FakeInlineHandle(this.url, this.log);

  final String url;
  final List<String> log;
  final List<VoidCallback> _listeners = [];
  bool _initialized = false;
  bool _playing = false;
  bool disposed = false;
  bool failInitialize = false;
  bool hasErrorFlag = false;
  String? errorDescriptionValue;
  double volume = 1;
  Duration _position = Duration.zero;
  final Duration _duration = const Duration(seconds: 12);

  void _notify() {
    for (final listener in List<VoidCallback>.of(_listeners)) {
      listener();
    }
  }

  @override
  Future<void> initialize() async {
    log.add('init:$url');
    if (failInitialize) throw StateError('fake init failed');
    _initialized = true;
    _notify();
  }

  @override
  Future<void> play() async {
    if (_playing) return;
    _playing = true;
    log.add('play:$url');
    _notify();
  }

  @override
  Future<void> pause() async {
    if (!_playing) return;
    _playing = false;
    log.add('pause:$url');
    _notify();
  }

  @override
  Future<void> setVolume(double value) async {
    volume = value;
  }

  @override
  Future<void> seekTo(Duration position) async {
    _position = position;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    _initialized = false;
    _playing = false;
    _notify();
    _listeners.clear();
    log.add('dispose:$url');
  }

  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);

  @override
  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  @override
  bool get isInitialized => _initialized;

  @override
  bool get isPlaying => _playing;

  @override
  bool get hasError => hasErrorFlag;

  @override
  String? get errorDescription => errorDescriptionValue;

  @override
  Duration get position => _position;

  @override
  Duration get duration => _duration;

  @override
  Widget buildView() => const ColoredBox(
    key: ValueKey('fake-video-view'),
    color: Color(0xFF000000),
  );
}

Future<FrostedSettings> _settings(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  return FrostedSettings(await SharedPreferences.getInstance());
}

TiebaThread _videoThread() => const TiebaThread(
  id: 7,
  threadId: 7,
  title: '内联视频测试帖',
  abstractText: '信息流卡片里的视频摘要',
  forumName: '测试吧',
  video: TiebaVideo(
    videoUrl: 'https://v.example/card.mp4',
    thumbnailUrl: '',
    duration: 65,
  ),
  author: TiebaUser(id: 1, name: 'demo', nameShow: '演示用户'),
);

Future<void> _pumpThreadCard(
  WidgetTester tester, {
  required FrostedSettings settings,
  required TiebaThread thread,
  required VoidCallback onTap,
}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<FrostedSettings>.value(
      value: settings,
      child: material.MaterialApp(
        localizationsDelegates: FrostedUiLocalizations.delegates,
        supportedLocales: const [Locale('en', 'US')],
        locale: const Locale('en', 'US'),
        home: material.Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: ThreadCard(thread: thread, onTap: onTap),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    InlineVideo.debugHandleFactory = null;
  });

  tearDown(() {
    InlineVideo.debugHandleFactory = null;
  });

  test('resolveInlineVideoUrl 补全协议相对地址并拒绝非 http(s) 地址', () {
    expect(
      resolveInlineVideoUrl('//v.example/a.mp4'),
      equals('https://v.example/a.mp4'),
    );
    expect(
      resolveInlineVideoUrl(' https://v.example/a.mp4 '),
      equals('https://v.example/a.mp4'),
    );
    expect(resolveInlineVideoUrl(''), isEmpty);
    expect(resolveInlineVideoUrl('   '), isEmpty);
    expect(resolveInlineVideoUrl('javascript:alert(1)'), isEmpty);
    expect(resolveInlineVideoUrl('not a url'), isEmpty);
  });

  testWidgets('可见时默认静音自动播放，点画面暂停/继续且不误触外层卡片，静音/详情按钮独立', (tester) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final handles = <String, _FakeInlineHandle>{};
    final log = <String>[];
    final coordinator = InlineVideoPlaybackCoordinator();
    var outerTaps = 0;
    var openDetailCalls = 0;
    const url = 'https://v.example/one.mp4';

    await tester.pumpWidget(
      material.MaterialApp(
        home: material.Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 320,
              child: GestureDetector(
                key: const ValueKey('outer-card'),
                behavior: HitTestBehavior.opaque,
                onTap: () => outerTaps++,
                child: InlineVideo(
                  url: url,
                  durationSeconds: 65,
                  coordinator: coordinator,
                  handleFactory: (u) {
                    final handle = _FakeInlineHandle(u, log);
                    handles[u] = handle;
                    return handle;
                  },
                  onOpenDetail: () => openDetailCalls++,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    final handle = handles[url]!;
    expect(handle.isInitialized, isTrue);
    expect(handle.isPlaying, isTrue, reason: '可见时自动播放');
    expect(handle.volume, 0, reason: '自动播放默认静音');
    expect(coordinator.activeOwner, isNotNull);

    // 点画面：暂停，外层卡片不跳转；暂停时露出时长角标。
    await tester.tap(find.byKey(const ValueKey('inline-video-surface')));
    await tester.pump();
    expect(handle.isPlaying, isFalse);
    expect(outerTaps, 0);
    expect(coordinator.activeOwner, isNull);
    expect(find.text('1:05'), findsOneWidget);

    // 再点画面：继续播放，仍不触发外层。
    await tester.tap(find.byKey(const ValueKey('inline-video-surface')));
    await tester.pump();
    expect(handle.isPlaying, isTrue);
    expect(outerTaps, 0);

    // 静音开关只改音量，不暂停也不触发卡片跳转。
    await tester.tap(find.byKey(const ValueKey('inline-video-mute')));
    await tester.pump();
    expect(handle.volume, 1);
    expect(handle.isPlaying, isTrue);
    expect(outerTaps, 0);
    await tester.tap(find.byKey(const ValueKey('inline-video-mute')));
    await tester.pump();
    expect(handle.volume, 0);
    expect(outerTaps, 0);

    // 进入详情按钮：先停播并释放，再进入。
    await tester.tap(find.byKey(const ValueKey('inline-video-open')));
    await tester.pump();
    await tester.pump();
    expect(openDetailCalls, 1);
    expect(outerTaps, 0);
    expect(handle.isPlaying, isFalse);
    expect(handle.disposed, isTrue);
    expect(coordinator.activeOwner, isNull);
  });

  testWidgets('滚动离屏暂停并释放控制器，滚回视口重新创建播放', (tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final handles = <_FakeInlineHandle>[];
    final log = <String>[];
    final coordinator = InlineVideoPlaybackCoordinator();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    const url = 'https://v.example/scroll.mp4';

    await tester.pumpWidget(
      material.MaterialApp(
        home: material.Scaffold(
          body: ListView(
            controller: controller,
            children: [
              InlineVideo(
                url: url,
                coordinator: coordinator,
                handleFactory: (u) {
                  final handle = _FakeInlineHandle(u, log);
                  handles.add(handle);
                  return handle;
                },
              ),
              const SizedBox(height: 1400),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(handles, hasLength(1));
    final first = handles.first;
    expect(first.isPlaying, isTrue);
    expect(first.volume, 0);

    // 只露出底部约 20%（仍在 ListView 缓存范围内，控件没有被卸载）。
    controller.jumpTo(180);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(first.isPlaying, isFalse);
    expect(first.disposed, isTrue, reason: '离屏后应释放原生控制器');
    expect(coordinator.activeOwner, isNull);
    expect(find.byType(InlineVideo), findsOneWidget);

    controller.jumpTo(0);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(handles, hasLength(2), reason: '回到视口后重新创建播放器');
    final second = handles.last;
    expect(identical(first, second), isFalse);
    expect(second.isPlaying, isTrue);
    expect(second.volume, 0, reason: '重新自动播放仍然静音');
    expect(first.isPlaying, isFalse);
  });

  testWidgets('多张可见卡片同一时间只播放一个，点击另一张会抢占并暂停前一个', (tester) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final handles = <String, _FakeInlineHandle>{};
    final log = <String>[];
    final coordinator = InlineVideoPlaybackCoordinator();

    Widget card(String url) => InlineVideo(
      url: url,
      coordinator: coordinator,
      handleFactory: (u) {
        final handle = _FakeInlineHandle(u, log);
        handles[u] = handle;
        return handle;
      },
    );

    await tester.pumpWidget(
      material.MaterialApp(
        home: material.Scaffold(
          body: Column(
            children: [
              card('https://v.example/first.mp4'),
              card('https://v.example/second.mp4'),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();

    final first = handles['https://v.example/first.mp4']!;
    final second = handles['https://v.example/second.mp4']!;
    expect(first.isInitialized, isTrue);
    expect(second.isInitialized, isTrue);
    final playing = handles.values.where((h) => h.isPlaying).toList();
    expect(playing, hasLength(1), reason: '同一时刻最多一个内联视频在播');
    expect(second.isPlaying, isTrue, reason: '后开始播放的抢占');
    expect(first.isPlaying, isFalse);

    // 点第一张：抢占第二张，仍然只有一个在播。
    final firstRect = tester.getRect(
      find.byKey(const ValueKey('inline-video-surface')).first,
    );
    await tester.tapAt(firstRect.center);
    await tester.pump();
    await tester.pump();
    expect(first.isPlaying, isTrue);
    expect(second.isPlaying, isFalse);
    expect(handles.values.where((h) => h.isPlaying), hasLength(1));

    // 点第二张：反抢回来。
    final secondRect = tester.getRect(
      find.byKey(const ValueKey('inline-video-surface')).last,
    );
    await tester.tapAt(secondRect.center);
    await tester.pump();
    await tester.pump();
    expect(second.isPlaying, isTrue);
    expect(first.isPlaying, isFalse);
    expect(handles.values.where((h) => h.isPlaying), hasLength(1));

    // 整个列表销毁：两个控制器都被释放，仲裁清空。
    await tester.pumpWidget(const material.SizedBox.shrink());
    await tester.pump();
    expect(first.disposed, isTrue);
    expect(second.disposed, isTrue);
    expect(coordinator.activeOwner, isNull);
  });

  testWidgets('应用退后台暂停并释放，回到前台重新自动播放', (tester) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final handles = <_FakeInlineHandle>[];
    final coordinator = InlineVideoPlaybackCoordinator();
    const url = 'https://v.example/lifecycle.mp4';

    await tester.pumpWidget(
      material.MaterialApp(
        home: material.Scaffold(
          body: InlineVideo(
            url: url,
            coordinator: coordinator,
            handleFactory: (u) {
              final handle = _FakeInlineHandle(u, []);
              handles.add(handle);
              return handle;
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(handles, hasLength(1));
    expect(handles.first.isPlaying, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(handles.first.isPlaying, isFalse);
    expect(handles.first.disposed, isTrue);
    expect(coordinator.activeOwner, isNull);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(handles, hasLength(2));
    expect(handles.last.isPlaying, isTrue);
    expect(handles.last.volume, 0);
  });

  testWidgets('TickerMode 关闭（切到后台分栏）时暂停释放，重新开启后恢复自动播放', (tester) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final handles = <_FakeInlineHandle>[];
    final coordinator = InlineVideoPlaybackCoordinator();
    final enabled = ValueNotifier<bool>(true);
    addTearDown(enabled.dispose);
    const url = 'https://v.example/tab.mp4';

    await tester.pumpWidget(
      material.MaterialApp(
        home: material.Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: enabled,
            builder: (context, value, child) =>
                TickerMode(enabled: value, child: child!),
            child: InlineVideo(
              url: url,
              coordinator: coordinator,
              handleFactory: (u) {
                final handle = _FakeInlineHandle(u, []);
                handles.add(handle);
                return handle;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(handles, hasLength(1));
    expect(handles.first.isPlaying, isTrue);

    enabled.value = false;
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(handles.first.isPlaying, isFalse);
    expect(handles.first.disposed, isTrue);
    expect(coordinator.activeOwner, isNull);

    enabled.value = true;
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(handles, hasLength(2));
    expect(handles.last.isPlaying, isTrue);
    expect(handles.last.volume, 0);
  });
  testWidgets('ThreadCard 视频预览内联自动播放，点画面只切播放不误跳转，点标题与详情按钮正常进入', (tester) async {
    final handles = <String, _FakeInlineHandle>{};
    final log = <String>[];
    InlineVideo.debugHandleFactory = (url) {
      final handle = _FakeInlineHandle(url, log);
      handles[url] = handle;
      return handle;
    };
    final settings = await _settings({});
    var opened = 0;
    await _pumpThreadCard(
      tester,
      settings: settings,
      thread: _videoThread(),
      onTap: () => opened++,
    );

    expect(find.byType(InlineVideo), findsOneWidget);
    final handle = handles['https://v.example/card.mp4']!;
    expect(handle.isPlaying, isTrue, reason: '卡片可见时内联自动播放');
    expect(handle.volume, 0, reason: '自动播放默认静音');

    await tester.tap(find.byKey(const ValueKey('inline-video-surface')));
    await tester.pump();
    expect(handle.isPlaying, isFalse);
    expect(opened, 0, reason: '点击视频画面不应误进帖子');

    await tester.tap(find.byKey(const ValueKey('inline-video-surface')));
    await tester.pump();
    expect(handle.isPlaying, isTrue);
    expect(opened, 0);

    // 点标题仍进入帖子详情。
    await tester.tap(find.text('内联视频测试帖'));
    await tester.pump();
    expect(opened, 1);

    // 点视频右下角「进入详情」按钮：先停播释放，再进入帖子。
    await tester.tap(find.byKey(const ValueKey('inline-video-open')));
    await tester.pump();
    await tester.pump();
    expect(opened, 2);
    expect(handle.isPlaying, isFalse);
    expect(handle.disposed, isTrue);

    // 卡片整体销毁时同样释放（这里已释放的控制器不会被重复创建）。
    await tester.pumpWidget(const material.SizedBox.shrink());
    await tester.pump();
    expect(handle.disposed, isTrue);
  });

  testWidgets('无图模式 hide_media 下 ThreadCard 不渲染内联视频也不创建播放器', (tester) async {
    final handles = <String, _FakeInlineHandle>{};
    InlineVideo.debugHandleFactory = (url) {
      final handle = _FakeInlineHandle(url, []);
      handles[url] = handle;
      return handle;
    };
    final settings = await _settings({'hide_media': true});
    await _pumpThreadCard(
      tester,
      settings: settings,
      thread: _videoThread(),
      onTap: () {},
    );
    expect(settings.hideMedia, isTrue);
    expect(find.byType(InlineVideo), findsNothing);
    expect(handles, isEmpty);
    // 封面区域不在了，但标题与摘要仍正常显示。
    expect(find.text('内联视频测试帖'), findsOneWidget);
    expect(find.text('信息流卡片里的视频摘要'), findsOneWidget);
  });

  testWidgets('测试环境缺少 video_player 插件时安全降级，不抛异常且点击视频进入详情', (tester) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final coordinator = InlineVideoPlaybackCoordinator();
    var opened = 0;
    await tester.pumpWidget(
      material.MaterialApp(
        home: material.Scaffold(
          body: SizedBox(
            width: 320,
            child: InlineVideo(
              url: 'https://v.example/missing-plugin.mp4',
              coordinator: coordinator,
              onOpenDetail: () => opened++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('inline-video-surface')), findsOneWidget);
    expect(coordinator.activeOwner, isNull);

    await tester.tap(find.byKey(const ValueKey('inline-video-surface')));
    await tester.pump();
    expect(opened, 1, reason: '降级状态点画面直接进入详情');
    expect(tester.takeException(), isNull);
  });
}
