import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism_ui/prism_ui.dart';
import 'package:tieba_frosted/data/update_downloader.dart';
import 'package:tieba_frosted/data/updater.dart';
import 'package:tieba_frosted/ui/localizations.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/update_dialog.dart';

Widget _host(Widget child) {
  return PrismApp(
    theme: frostedTheme(
      brightness: Brightness.light,
      accentArgb: defaultAccent.toARGB32(),
    ),
    liquidGlass: null,
    localizationsDelegates: FrostedUiLocalizations.delegates,
    supportedLocales: const [Locale('zh', 'CN')],
    locale: const Locale('zh', 'CN'),
    builder: (context, inner) => ViewScope(
      size: MediaQuery.sizeOf(context),
      isMobile: true,
      child: inner ?? const SizedBox.shrink(),
    ),
    home: child,
  );
}

UpdateInfo _info({
  String version = '2.1.0',
  String fileName = 'TiebaFrosted-2.1.0.apk',
  String downloadUrl = 'http://127.0.0.1:1/apk',
  String pageUrl =
      'https://github.com/ashshay/TiebaFrosted/releases/tag/v2.1.0',
  int size = 0,
  String sha256 = '',
}) => UpdateInfo(
  version: version,
  tag: 'v$version',
  name: 'TiebaFrosted $version',
  notes: '测试更新',
  pageUrl: pageUrl,
  downloadUrl: downloadUrl,
  fileName: fileName,
  size: size,
  sha256: sha256,
);

/// 弹窗 UI 测试用的可控下载器：不触网、不写盘，只记录调用并发出状态。
class _FakeDownloader extends UpdateDownloader {
  _FakeDownloader({
    this.fakeInfo,
    UpdateDownloadState initialState = UpdateDownloadState.idle,
  }) : _fakeState = initialState;

  UpdateInfo? fakeInfo;
  UpdateDownloadState _fakeState;
  int _received = 0;
  int _total = 0;
  final double _bps = 0;
  double? _progress;
  String? _error;
  String? _path;

  int startCalls = 0;
  int cancelCalls = 0;
  int installCalls = 0;
  int recheckCalls = 0;
  UpdateInstallStatus installResult = UpdateInstallStatus.launched;

  @override
  UpdateDownloadState get state => _fakeState;

  @override
  UpdateInfo? get info => fakeInfo;

  @override
  int get received => _received;

  @override
  int get total => _total;

  @override
  double get bytesPerSecond => _bps;

  @override
  String? get filePath => _path;

  @override
  String? get error => _error;

  @override
  double? get progress =>
      _progress ??
      (_total > 0 ? (_received / _total).clamp(0.0, 1.0).toDouble() : null);

  void emit(
    UpdateDownloadState state, {
    String? error,
    int received = 0,
    int total = 0,
    double? progress,
    String? filePath,
  }) {
    _fakeState = state;
    _error = error;
    _received = received;
    _total = total;
    _progress = progress;
    _path = filePath;
    notifyListeners();
  }

  @override
  Future<bool> start(UpdateInfo info) async {
    startCalls++;
    fakeInfo = info;
    emit(
      UpdateDownloadState.downloading,
      received: 128,
      total: 256,
      progress: 0.5,
    );
    return true;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    emit(UpdateDownloadState.cancelled);
  }

  @override
  Future<UpdateInstallStatus> install() async {
    installCalls++;
    final next = switch (installResult) {
      UpdateInstallStatus.launched => UpdateDownloadState.ready,
      UpdateInstallStatus.needPermission => UpdateDownloadState.needPermission,
      UpdateInstallStatus.failed => UpdateDownloadState.failed,
    };
    emit(
      next,
      error: next == UpdateDownloadState.failed ? '安装失败' : null,
      received: _total,
      total: _total,
      progress: 1.0,
      filePath: _path,
    );
    return installResult;
  }

  @override
  Future<void> recheckInstallPermission() async {
    recheckCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('下载辅助解析与格式化', () {
    const hex =
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

    test('解析 SHA-256 digest、Content-Range、安全文件名与大小格式化', () {
      expect(parseSha256Digest('sha256:$hex'), hex);
      expect(parseSha256Digest('bad-digest'), '');
      expect(parseContentRangeTotal('bytes 100-199/500'), 500);
      expect(parseContentRangeTotal('bytes */500'), 500);
      expect(parseContentRangeTotal(null), 0);
      expect(
        sanitizeUpdateFileName('../../evil name.apk', '2.1.0'),
        'evil_name.apk',
      );
      expect(
        sanitizeUpdateFileName('', '2.1.0', fallbackExtension: '.msix'),
        'tiebafrosted-2.1.0.msix',
      );
      expect(
        sanitizeUpdateFileName(
          'TiebaFrosted-2.1.0-windows.msixbundle',
          '2.1.0',
        ),
        'TiebaFrosted-2.1.0-windows.msixbundle',
      );
      expect(formatTransferBytes(512), '512 B');
      expect(formatTransferBytes(2048), '2.0 KB');
      expect(formatTransferBytes(12 * 1024 * 1024), '12.0 MB');
      expect(formatTransferSpeed(2 * 1024 * 1024), '2.0 MB/s');
      expect(formatTransferSpeed(0), '');
    });
  });

  group('UpdateDownloader 流式下载、续传、取消与安装状态', () {
    late Directory tmp;
    late HttpServer server;
    late List<int> payload;
    late String payloadSha;
    HttpOverrides? prevHttpOverrides;
    bool supportRange = true;
    int failFirstRequests = 0;
    bool slowStream = false;
    int requestCount = 0;
    String? lastRangeHeader;

    Future<void> sendBody(
      HttpRequest req,
      List<int> data, {
      required bool partial,
    }) async {
      req.response.statusCode = partial
          ? HttpStatus.partialContent
          : HttpStatus.ok;
      if (partial) {
        final start = payload.length - data.length;
        req.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-${payload.length - 1}/${payload.length}',
        );
      }
      req.response.contentLength = data.length;
      if (!slowStream) {
        req.response.add(data);
        await req.response.close();
        return;
      }
      const chunkSize = 4096;
      for (var i = 0; i < data.length; i += chunkSize) {
        final end = i + chunkSize > data.length ? data.length : i + chunkSize;
        req.response.add(data.sublist(i, end));
        await req.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      await req.response.close();
    }

    setUp(() async {
      prevHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      tmp = await Directory.systemTemp.createTemp('tiebafrosted_updater_test_');
      payload = List<int>.generate(128 * 1024, (i) => i % 251);
      payloadSha = sha256.convert(payload).toString();
      supportRange = true;
      failFirstRequests = 0;
      slowStream = false;
      requestCount = 0;
      lastRangeHeader = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        try {
          if (req.uri.path != '/apk') {
            req.response.statusCode = HttpStatus.notFound;
            await req.response.close();
            return;
          }
          requestCount++;
          if (failFirstRequests > 0) {
            failFirstRequests--;
            req.response.statusCode = HttpStatus.internalServerError;
            await req.response.close();
            return;
          }
          lastRangeHeader = req.headers.value(HttpHeaders.rangeHeader);
          if (supportRange && lastRangeHeader != null) {
            final match = RegExp(r'bytes=(\d+)-').firstMatch(lastRangeHeader!);
            if (match != null) {
              final start = int.parse(match.group(1)!);
              if (start >= payload.length) {
                req.response.statusCode =
                    HttpStatus.requestedRangeNotSatisfiable;
                await req.response.close();
                return;
              }
              await sendBody(req, payload.sublist(start), partial: true);
              return;
            }
          }
          await sendBody(req, payload, partial: false);
        } on Object {
          try {
            await req.response.close();
          } on Object {
            // 客户端取消后连接已关闭。
          }
        }
      });
    });

    tearDown(() async {
      HttpOverrides.global = prevHttpOverrides;
      await server.close(force: true);
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });

    test('完整下载、SHA-256 校验、缓存命中与状态通知', () async {
      final downloader = UpdateDownloader(
        cacheDirProvider: () async => tmp,
        allowHttpForTest: true,
      );
      final states = <UpdateDownloadState>[];
      downloader.addListener(() => states.add(downloader.state));
      final info = _info(
        downloadUrl: 'http://127.0.0.1:${server.port}/apk',
        size: payload.length,
        sha256: payloadSha,
      );
      final ok = await downloader.start(info);
      expect(ok, isTrue);
      expect(downloader.state, UpdateDownloadState.ready);
      expect(downloader.error, isNull);
      expect(downloader.progress, 1.0);
      expect(downloader.received, payload.length);
      expect(downloader.total, payload.length);
      expect(states, contains(UpdateDownloadState.downloading));
      expect(states, contains(UpdateDownloadState.verifying));
      expect(states.last, UpdateDownloadState.ready);
      expect(downloader.filePath, isNotNull);
      expect(p.basename(downloader.filePath!), 'TiebaFrosted-2.1.0.apk');
      expect(await File(downloader.filePath!).readAsBytes(), payload);
      expect(requestCount, 1);

      // 再次触发应直接复用已校验的缓存，不再发请求。
      final cachedOk = await downloader.start(info);
      expect(cachedOk, isTrue);
      expect(downloader.state, UpdateDownloadState.ready);
      expect(requestCount, 1);
    });

    test('从 .part 断点续传（Range 206）并拼出完整文件', () async {
      final updatesDir = Directory(p.join(tmp.path, 'updates'));
      await updatesDir.create(recursive: true);
      final partFile = File(
        p.join(updatesDir.path, 'TiebaFrosted-2.1.0.apk.part'),
      );
      await partFile.writeAsBytes(payload.sublist(0, 32 * 1024));
      final downloader = UpdateDownloader(
        cacheDirProvider: () async => tmp,
        allowHttpForTest: true,
      );
      final info = _info(
        downloadUrl: 'http://127.0.0.1:${server.port}/apk',
        size: payload.length,
        sha256: payloadSha,
      );
      final ok = await downloader.start(info);
      expect(ok, isTrue);
      expect(downloader.state, UpdateDownloadState.ready);
      expect(lastRangeHeader, 'bytes=${32 * 1024}-');
      expect(await File(downloader.filePath!).readAsBytes(), payload);
      expect(requestCount, 1);
    });

    test('本地 .part 已完整但无最终文件时，416 后回退整包重下', () async {
      final updatesDir = Directory(p.join(tmp.path, 'updates'));
      await updatesDir.create(recursive: true);
      final partFile = File(
        p.join(updatesDir.path, 'TiebaFrosted-2.1.0.apk.part'),
      );
      await partFile.writeAsBytes(payload);
      final downloader = UpdateDownloader(
        cacheDirProvider: () async => tmp,
        allowHttpForTest: true,
      );
      final info = _info(
        downloadUrl: 'http://127.0.0.1:${server.port}/apk',
        size: 0,
        sha256: payloadSha,
      );
      final ok = await downloader.start(info);
      expect(ok, isTrue);
      expect(downloader.state, UpdateDownloadState.ready);
      expect(requestCount, 2);
      expect(await partFile.exists(), isFalse);
      expect(await File(downloader.filePath!).readAsBytes(), payload);
    });

    test('下载失败保留可重试状态，重试后成功进入 ready', () async {
      final downloader = UpdateDownloader(
        cacheDirProvider: () async => tmp,
        allowHttpForTest: true,
      );
      final info = _info(
        downloadUrl: 'http://127.0.0.1:${server.port}/apk',
        size: payload.length,
        sha256: payloadSha,
      );
      failFirstRequests = 1;
      final first = await downloader.start(info);
      expect(first, isFalse);
      expect(downloader.state, UpdateDownloadState.failed);
      expect(downloader.error, contains('HTTP 500'));
      final second = await downloader.start(info);
      expect(second, isTrue);
      expect(downloader.state, UpdateDownloadState.ready);
      expect(downloader.error, isNull);
      expect(await File(downloader.filePath!).readAsBytes(), payload);
      expect(requestCount, 2);
    });

    test('SHA-256 不匹配时失败并清理 .part', () async {
      final downloader = UpdateDownloader(
        cacheDirProvider: () async => tmp,
        allowHttpForTest: true,
      );
      final info = _info(
        downloadUrl: 'http://127.0.0.1:${server.port}/apk',
        size: payload.length,
        sha256: '0' * 64,
      );
      final ok = await downloader.start(info);
      expect(ok, isFalse);
      expect(downloader.state, UpdateDownloadState.failed);
      expect(downloader.error, contains('SHA-256'));
      final updatesDir = Directory(p.join(tmp.path, 'updates'));
      expect(
        File(
          p.join(updatesDir.path, 'TiebaFrosted-2.1.0.apk.part'),
        ).existsSync(),
        isFalse,
      );
      expect(
        File(p.join(updatesDir.path, 'TiebaFrosted-2.1.0.apk')).existsSync(),
        isFalse,
      );
    });

    test('下载中取消：状态变为 cancelled、清理 .part 且不会被迟到异常覆盖', () async {
      slowStream = true;
      final downloader = UpdateDownloader(
        cacheDirProvider: () async => tmp,
        allowHttpForTest: true,
      );
      final info = _info(
        downloadUrl: 'http://127.0.0.1:${server.port}/apk',
        size: payload.length,
        sha256: payloadSha,
      );
      final firstChunk = Completer<void>();
      downloader.addListener(() {
        if (!firstChunk.isCompleted &&
            downloader.state == UpdateDownloadState.downloading &&
            downloader.received >= 4096) {
          firstChunk.complete();
        }
      });
      final startFuture = downloader.start(info);
      await firstChunk.future.timeout(const Duration(seconds: 5));
      expect(downloader.progress, isNotNull);
      expect(downloader.progress!, lessThan(1.0));
      await downloader.cancel();
      expect(await startFuture, isFalse);
      expect(downloader.state, UpdateDownloadState.cancelled);
      expect(downloader.error, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(downloader.state, UpdateDownloadState.cancelled);
      final updatesDir = Directory(p.join(tmp.path, 'updates'));
      expect(
        await File(
          p.join(updatesDir.path, 'TiebaFrosted-2.1.0.apk.part'),
        ).exists(),
        isFalse,
      );
      expect(
        await File(p.join(updatesDir.path, 'TiebaFrosted-2.1.0.apk')).exists(),
        isFalse,
      );
    });

    test('拒绝非 HTTPS 地址与未提供安装包的发布页地址', () async {
      final downloader = UpdateDownloader(cacheDirProvider: () async => tmp);
      final insecure = _info(
        downloadUrl: 'http://127.0.0.1:${server.port}/apk',
        size: payload.length,
      );
      expect(await downloader.start(insecure), isFalse);
      expect(downloader.state, UpdateDownloadState.failed);
      expect(downloader.error, contains('HTTPS'));
      expect(requestCount, 0);

      final pageOnly = _info(
        downloadUrl:
            'https://github.com/ashshay/TiebaFrosted/releases/tag/v2.1.0',
      );
      expect(await downloader.start(pageOnly), isFalse);
      expect(downloader.state, UpdateDownloadState.failed);
      expect(downloader.error, contains('安装包'));
    });

    test('安装状态：needPermission → 授权后 ready → launched，失败时错误可见', () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var canInstall = false;
      var installResult = 'need_permission';
      var permissionSettingsOpened = false;
      UpdateInstaller.debugPlatformOverride = TargetPlatform.android;
      addTearDown(() {
        UpdateInstaller.debugPlatformOverride = null;
        messenger.setMockMethodCallHandler(UpdateInstaller.channel, null);
      });
      messenger.setMockMethodCallHandler(UpdateInstaller.channel, (call) async {
        switch (call.method) {
          case 'canRequestPackageInstalls':
            return canInstall;
          case 'openInstallPermissionSettings':
            permissionSettingsOpened = true;
            return true;
          case 'installApk':
            return installResult;
          default:
            return null;
        }
      });

      final downloader = UpdateDownloader(
        cacheDirProvider: () async => tmp,
        allowHttpForTest: true,
      );
      final info = _info(
        downloadUrl: 'http://127.0.0.1:${server.port}/apk',
        size: payload.length,
        sha256: payloadSha,
      );
      expect(await downloader.start(info), isTrue);
      expect(downloader.state, UpdateDownloadState.ready);

      expect(await downloader.install(), UpdateInstallStatus.needPermission);
      expect(downloader.state, UpdateDownloadState.needPermission);
      expect(downloader.error, isNull);

      await downloader.recheckInstallPermission();
      expect(downloader.state, UpdateDownloadState.needPermission);
      canInstall = true;
      await downloader.recheckInstallPermission();
      expect(downloader.state, UpdateDownloadState.ready);

      expect(await UpdateInstaller.openInstallPermissionSettings(), isTrue);
      expect(permissionSettingsOpened, isTrue);

      installResult = 'launched';
      expect(await downloader.install(), UpdateInstallStatus.launched);
      expect(downloader.state, UpdateDownloadState.ready);

      installResult = 'failed';
      expect(await downloader.install(), UpdateInstallStatus.failed);
      expect(downloader.state, UpdateDownloadState.failed);
      expect(downloader.error, contains('安装器'));
    });

    test('Android 通道未实现 / 安装包失效时安全失败且错误可见', () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      UpdateInstaller.debugPlatformOverride = TargetPlatform.android;
      addTearDown(() {
        UpdateInstaller.debugPlatformOverride = null;
        messenger.setMockMethodCallHandler(UpdateInstaller.channel, null);
      });
      final downloader = UpdateDownloader(
        cacheDirProvider: () async => tmp,
        allowHttpForTest: true,
      );
      final info = _info(
        downloadUrl: 'http://127.0.0.1:${server.port}/apk',
        size: payload.length,
        sha256: payloadSha,
      );
      expect(await downloader.start(info), isTrue);
      // 没有原生 handler：MissingPluginException 被吞掉并降级为 failed。
      expect(await downloader.install(), UpdateInstallStatus.failed);
      expect(downloader.state, UpdateDownloadState.failed);
      expect(downloader.error, isNotNull);
      expect(downloader.error, contains('安装器'));

      final empty = UpdateDownloader(cacheDirProvider: () async => tmp);
      expect(await empty.install(), UpdateInstallStatus.failed);
      expect(empty.state, UpdateDownloadState.failed);
      expect(empty.error, contains('失效'));
    });

    test('桌面端使用系统打开入口；iOS 与单测环境默认安全降级', () async {
      final opened = <String>[];
      UpdateInstaller.debugOpenOverride = (path) async {
        opened.add(path);
        return true;
      };
      addTearDown(() {
        UpdateInstaller.debugPlatformOverride = null;
        UpdateInstaller.debugOpenOverride = null;
      });

      UpdateInstaller.debugPlatformOverride = TargetPlatform.windows;
      expect(UpdateInstaller.isSupported, isTrue);
      expect(
        await UpdateInstaller.installPackage('C:/tmp/TiebaFrosted.msix'),
        UpdateInstallStatus.launched,
      );
      expect(opened, ['C:/tmp/TiebaFrosted.msix']);

      UpdateInstaller.debugPlatformOverride = TargetPlatform.iOS;
      expect(UpdateInstaller.isSupported, isFalse);
      expect(
        await UpdateInstaller.installPackage('C:/tmp/TiebaFrosted.ipa'),
        UpdateInstallStatus.failed,
      );
      expect(opened, hasLength(1));

      // 不覆盖平台时，flutter test 宿主（Windows）也不会真的拉起 explorer/open。
      UpdateInstaller.debugPlatformOverride = null;
      expect(UpdateInstaller.activePlatform, isNull);
      expect(UpdateInstaller.isSupported, isFalse);
      expect(
        await UpdateInstaller.installPackage('C:/tmp/TiebaFrosted.msix'),
        UpdateInstallStatus.failed,
      );
      expect(opened, hasLength(1));
    });
  });

  group('更新下载弹窗 UI', () {
    late UpdateInfo info;

    setUp(() {
      info = _info(downloadUrl: 'http://127.0.0.1:1/apk');
    });

    testWidgets('下载进度、取消、重试与后台下载均可从弹窗驱动', (tester) async {
      final fake = _FakeDownloader();
      var openReleaseTaps = 0;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showUpdateDownloadDialog(
                  context,
                  info,
                  downloader: fake,
                  onOpenRelease: () => openReleaseTaps++,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(fake.startCalls, 1);
      expect(find.text('正在下载 v2.1.0'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('128 B / 256 B'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
      expect(find.text('后台下载'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(fake.cancelCalls, 1);
      expect(find.text('已取消下载'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      expect(find.text('浏览器下载'), findsOneWidget);

      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(fake.startCalls, 2);
      expect(find.text('正在下载 v2.1.0'), findsOneWidget);

      await tester.tap(find.text('后台下载'));
      await tester.pumpAndSettle();
      expect(find.text('应用更新'), findsNothing);
      expect(fake.cancelCalls, 1);
      expect(openReleaseTaps, 0);
    });

    testWidgets('下载完成自动安装，权限不足时提供授权入口', (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      UpdateInstaller.debugPlatformOverride = TargetPlatform.android;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(UpdateInstaller.channel, (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'openInstallPermissionSettings' => true,
          'canRequestPackageInstalls' => false,
          _ => null,
        };
      });
      addTearDown(() {
        UpdateInstaller.debugPlatformOverride = null;
        messenger.setMockMethodCallHandler(UpdateInstaller.channel, null);
      });

      final fake = _FakeDownloader()
        ..installResult = UpdateInstallStatus.needPermission;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () =>
                    showUpdateDownloadDialog(context, info, downloader: fake),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(fake.startCalls, 1);
      expect(find.text('正在下载 v2.1.0'), findsOneWidget);

      fake.emit(
        UpdateDownloadState.ready,
        received: 2048,
        total: 2048,
        progress: 1.0,
        filePath: '/tmp/TiebaFrosted-2.1.0.apk',
      );
      await tester.pumpAndSettle();
      expect(fake.installCalls, 1);
      expect(find.text('需要安装权限'), findsOneWidget);
      expect(find.text('前往授权'), findsOneWidget);
      expect(find.text('稍后'), findsOneWidget);

      await tester.tap(find.text('前往授权'));
      await tester.pump();
      expect(calls, contains('openInstallPermissionSettings'));
    });

    testWidgets('已就绪的安装包打开弹窗时不自动安装，点击立即安装可再次调起', (tester) async {
      final fake =
          _FakeDownloader(
            fakeInfo: info,
            initialState: UpdateDownloadState.ready,
          )..emit(
            UpdateDownloadState.ready,
            received: 4096,
            total: 4096,
            progress: 1.0,
            filePath: '/tmp/TiebaFrosted-2.1.0.apk',
          );
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () =>
                    showUpdateDownloadDialog(context, info, downloader: fake),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(fake.startCalls, 0);
      expect(fake.installCalls, 0);
      expect(find.text('安装包已就绪'), findsOneWidget);
      expect(find.textContaining('已下载完成'), findsOneWidget);

      await tester.tap(find.text('立即安装'));
      await tester.pumpAndSettle();
      expect(fake.installCalls, 1);
      expect(find.text('安装包已就绪'), findsOneWidget);
    });

    testWidgets('下载失败时展示错误与重试/浏览器下载入口', (tester) async {
      final downloader = UpdateDownloader(
        cacheDirProvider: () async => throw StateError('unused'),
      );
      final blocked = _info(downloadUrl: 'http://example.com/TiebaFrosted.apk');
      var browserTaps = 0;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showUpdateDownloadDialog(
                  context,
                  blocked,
                  downloader: downloader,
                  onOpenRelease: () => browserTaps++,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('更新下载失败'), findsOneWidget);
      expect(find.text('不支持的下载地址（仅支持 HTTPS）'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      expect(find.text('浏览器下载'), findsOneWidget);

      await tester.tap(find.text('浏览器下载'));
      await tester.pumpAndSettle();
      expect(browserTaps, 1);
      expect(find.text('更新下载失败'), findsNothing);
    });

    testWidgets('startAppUpdate 对无附件/发布页回退，对有直链版本打开下载弹窗', (tester) async {
      final pageOnly = _info(
        downloadUrl:
            'https://github.com/ashshay/TiebaFrosted/releases/tag/v2.1.0',
      );
      final direct = _info(
        downloadUrl: 'https://example.com/TiebaFrosted-2.1.0.apk',
      );
      final fake = _FakeDownloader();
      var releaseTaps = 0;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => startAppUpdate(
                    context,
                    pageOnly,
                    downloader: fake,
                    onOpenRelease: () => releaseTaps++,
                  ),
                  child: const Text('release'),
                ),
                TextButton(
                  onPressed: () => startAppUpdate(
                    context,
                    direct,
                    downloader: fake,
                    onOpenRelease: () {},
                  ),
                  child: const Text('direct'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('release'));
      await tester.pumpAndSettle();
      expect(releaseTaps, 1);
      expect(fake.startCalls, 0);
      expect(find.text('应用更新'), findsNothing);

      await tester.tap(find.text('direct'));
      await tester.pumpAndSettle();
      expect(fake.startCalls, 1);
      expect(find.text('正在下载 v2.1.0'), findsOneWidget);
    });
  });
}
