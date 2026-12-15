import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/data/cookie_vault.dart';
import 'package:tieba_frosted/data/image_cache.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/store.dart';

void main() {
  // evictUrl 会碰 Flutter 解码缓存（PaintingBinding），先把测试绑定拉起来。
  TestWidgetsFlutterBinding.ensureInitialized();

  group('吧友备注（本地）', () {
    late SharedPreferences prefs;
    late FrostedStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      store = FrostedStore(
        db: LocalDb.inMemory(),
        prefs: prefs,
        cookies: CookieVault(),
      );
      await store.init();
    });

    test('备注写入后可读，nameFor 优先用备注', () async {
      await store.setRemark(uid: 1001, remark: '  老同学  ');
      expect(store.remarkFor(1001), '老同学');
      expect(store.nameFor(1001, '贴吧原昵称'), '老同学');
      // 没设备注的人仍用原昵称。
      expect(store.nameFor(2002, '路人甲'), '路人甲');
      expect(store.remarkFor(0), '');
    });

    test('空串等于清除备注；uid 非法时忽略', () async {
      await store.setRemark(uid: 1001, remark: '老同学');
      await store.setRemark(uid: 1001, remark: '');
      expect(store.remarkFor(1001), '');
      expect(store.nameFor(1001, '贴吧原昵称'), '贴吧原昵称');
      await store.setRemark(uid: 0, remark: '无效');
      expect(store.remarks, isEmpty);
    });

    test('备注落盘，重建 Store 后仍在', () async {
      await store.setRemark(uid: 3003, remark: '高中同桌');
      final again = FrostedStore(
        db: LocalDb.inMemory(),
        prefs: prefs,
        cookies: CookieVault(),
      );
      await again.init();
      expect(again.remarkFor(3003), '高中同桌');
    });
  });

  group('头像缓存按 URL 作废', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tieba_avatar_evict_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('evictUrl 清掉字节缓存与磁盘文件并抬代次，下次取会重新回源', () async {
      var requests = 0;
      final first = Uint8List.fromList([1, 2, 3, 4]);
      final second = Uint8List.fromList([5, 6, 7, 8]);
      final dio = Dio()
        ..httpClientAdapter = _CountingAdapter(() async {
          requests++;
          return ResponseBody.fromBytes(requests == 1 ? first : second, 200);
        });
      final cache = TiebaImageCache(
        dio: dio,
        cacheDirProvider: () async => tempDir,
      );
      const url = 'https://gss0.bdstatic.com/6LZ1dD3d1sgCo2Kml5_Y_D3/sys/portrait/item/tb.1.example';

      expect(await cache.getBytes(url), first);
      // 落盘是后台异步的：轮询等它写完，别在高负载的整套测试里赌 60ms 够用。
      for (var i = 0; i < 40; i++) {
        if (await cache.hasCached(url) && cache.peekMemoryBytes(url) != null) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(await cache.hasCached(url), isTrue);

      final before = cache.revisionOf(url);
      await cache.evictUrl(url);
      expect(cache.revisionOf(url), before + 1);
      expect(cache.peekMemoryBytes(url), isNull);
      expect(await cache.hasCached(url), isFalse);

      // 地址不变、内容换新：作废后必须回到网络取到第二份内容。
      expect(await cache.getBytes(url), second);
      expect(requests, 2);
    });

    test('provider 的 key 跟着代次走：作废前后不相等', () async {
      final cache = TiebaImageCache(
        dio: Dio(),
        cacheDirProvider: () async => tempDir,
      );
      const url = 'https://gss0.bdstatic.com/x/tb.1.same-path';
      final p0 = TiebaCachedImageProvider(url, cacheWidth: 160, cache: cache);
      final same = TiebaCachedImageProvider(url, cacheWidth: 160, cache: cache);
      expect(p0, same);
      await cache.evictUrl(url);
      final p1 = TiebaCachedImageProvider(url, cacheWidth: 160, cache: cache);
      expect(p1, isNot(p0));
    });

    test('空地址作废是安全空操作', () async {
      final cache = TiebaImageCache(
        dio: Dio(),
        cacheDirProvider: () async => tempDir,
      );
      await cache.evictUrl('');
      expect(cache.revisionOf(''), 0);
    });
  });
}

class _CountingAdapter implements HttpClientAdapter {
  _CountingAdapter(this._handler);

  final Future<ResponseBody> Function() _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _handler();

  @override
  void close({bool force = false}) {}
}
