import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tieba_frosted/core/device.dart';
import 'package:tieba_frosted/data/api.dart';
import 'package:tieba_frosted/data/native_http.dart';
import 'package:tieba_frosted/ui/widgets/common.dart';

class _FallbackRecorderAdapter implements HttpClientAdapter {
  RequestOptions? lastOptions;
  Uint8List? lastBody;
  bool closed = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastOptions = options;
    if (requestStream != null) {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in requestStream) {
        builder.add(chunk);
      }
      lastBody = builder.takeBytes();
    }
    return ResponseBody.fromString(
      '{"ok":true}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {
    closed = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = IosNativeHttpAdapter.defaultChannel;

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('createFrostedHttpAdapter', () {
    test('按开关选择 iOS 原生适配器或默认适配器', () {
      final iosAdapter = createFrostedHttpAdapter(useIosNative: true);
      final otherAdapter = createFrostedHttpAdapter(useIosNative: false);
      expect(iosAdapter, isA<IosNativeHttpAdapter>());
      expect(otherAdapter, isNot(isA<IosNativeHttpAdapter>()));
      iosAdapter.close(force: true);
      otherAdapter.close(force: true);
    });
  });

  group('IosNativeHttpAdapter', () {
    test('通过原生通道完成 verifyLogin 请求、透传签名表单并吸收 Set-Cookie', () async {
      final captured = <Map<String, dynamic>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'request') {
              final args = Map<String, dynamic>.from(call.arguments as Map);
              captured.add(args);
              final url = args['url'] as String;
              if (url.contains('/c/s/login')) {
                return <String, dynamic>{
                  'statusCode': 200,
                  'reasonPhrase': 'OK',
                  'isRedirect': false,
                  'redirects': <Map<String, dynamic>>[],
                  'headers': <String, List<String>>{
                    'Content-Type': ['application/json; charset=utf-8'],
                    'Set-Cookie': ['FOO=bar', 'BAIDUID=FROM_NATIVE:FG=1'],
                  },
                  'body': Uint8List.fromList(
                    utf8.encode(
                      '{"error_code":"0","user":{"id":"42","name":"zhige","name_show":"直格-","portrait":"p1"},"anti":{"tbs":"tbs_ok"}}',
                    ),
                  ),
                };
              }
              return <String, dynamic>{
                'statusCode': 200,
                'reasonPhrase': 'OK',
                'isRedirect': false,
                'redirects': <Map<String, dynamic>>[],
                'headers': <String, List<String>>{},
                'body': Uint8List(0),
              };
            }
            return null;
          });

      final device = TiebaDevice.ephemeral();
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 30),
          sendTimeout: const Duration(seconds: 30),
          responseType: ResponseType.plain,
        ),
      )..httpClientAdapter = IosNativeHttpAdapter();
      final api = TiebaApi(
        device: device,
        dio: dio,
        credentialProvider: () => (
          bduss: '',
          stoken: '',
          tbs: '',
          uid: '',
          zid: '',
          webCookie: '',
        ),
      );

      final info = await api.verifyLogin(bduss: 'BDUSS_ABC', stoken: 'ST_XYZ');

      expect(info.uid, '42');
      expect(info.nameShow, '直格-');
      expect(info.tbs, 'tbs_ok');
      expect(device.baiduId, 'FROM_NATIVE:FG=1');

      final loginCall = captured.first;
      expect(loginCall['method'], 'POST');
      expect(loginCall['url'], 'https://c.tieba.baidu.com/c/s/login');
      expect(loginCall['timeoutMs'], 30000);
      final headers = Map<String, dynamic>.from(loginCall['headers'] as Map);
      expect(headers['cookie'], 'ka=open');
      final bodyText = utf8.decode(loginCall['body'] as Uint8List);
      expect(bodyText, contains('bdusstoken=BDUSS_ABC%7Cnull'));
      expect(bodyText, contains('stoken=ST_XYZ'));
      expect(bodyText, contains('&sign='));
    });

    test('保留二进制响应体与重定向轨迹', () async {
      final pngBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            return <String, dynamic>{
              'statusCode': 200,
              'reasonPhrase': 'OK',
              'isRedirect': true,
              'redirects': [
                {
                  'statusCode': 302,
                  'method': 'GET',
                  'location': 'https://imgsrc.baidu.com/final.png',
                },
              ],
              'headers': <String, List<String>>{
                'content-type': ['image/png'],
                'content-length': ['4'],
              },
              'body': pngBytes,
            };
          });

      final dio = Dio()..httpClientAdapter = IosNativeHttpAdapter();
      final resp = await dio.get<List<int>>(
        'http://imgsrc.baidu.com/origin.png',
        options: Options(responseType: ResponseType.bytes),
      );

      expect(resp.statusCode, 200);
      expect(resp.isRedirect, isTrue);
      expect(resp.redirects, hasLength(1));
      expect(
        resp.redirects.first.location.toString(),
        'https://imgsrc.baidu.com/final.png',
      );
      expect(resp.data, pngBytes);
    });

    test('结构化 PlatformException 映射到正确的 DioExceptionType 与中文提示', () async {
      Future<DioException> runWithNativeError(String code, String msg) async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              throw PlatformException(
                code: code,
                message: msg,
                details: {'domain': 'NSURLErrorDomain', 'code': -1001},
              );
            });
        final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 20)))
          ..httpClientAdapter = IosNativeHttpAdapter();
        try {
          await dio.get<String>('https://c.tieba.baidu.com/c/s/login');
          fail('expected DioException for $code');
        } on DioException catch (e) {
          return e;
        }
      }

      final timeout = await runWithNativeError('timeout', 'The request timed out.');
      expect(timeout.type, DioExceptionType.connectionTimeout);
      expect(cleanError(timeout), contains('连接超时（c.tieba.baidu.com）'));
      expect(cleanError(timeout), contains('无线数据'));

      final dataBlocked = await runWithNativeError(
        'data_not_allowed',
        'Cellular data is turned off.',
      );
      expect(dataBlocked.type, DioExceptionType.connectionError);
      expect(cleanError(dataBlocked), contains('无线数据'));

      final offline = await runWithNativeError(
        'not_connected',
        'The Internet connection appears to be offline.',
      );
      expect(offline.type, DioExceptionType.connectionError);
      expect(cleanError(offline), contains('无网络连接'));

      final dns = await runWithNativeError('dns_error', 'Cannot find host.');
      expect(dns.type, DioExceptionType.connectionError);
      expect(cleanError(dns), contains('域名解析失败（c.tieba.baidu.com）'));

      final cert = await runWithNativeError('bad_certificate', 'Untrusted cert');
      expect(cert.type, DioExceptionType.badCertificate);
      expect(cleanError(cert), contains('HTTPS 证书校验失败（c.tieba.baidu.com）'));

      final ats = await runWithNativeError('ats_blocked', 'ATS blocked');
      expect(ats.type, DioExceptionType.connectionError);
      expect(cleanError(ats), contains('明文 HTTP'));
    });

    test('CancelToken 取消时向原生通道发送同编号 cancel', () async {
      final requestStarted = Completer<int>();
      final cancelledIds = <int>[];
      final nativeCompleter = Completer<Map<String, dynamic>>();

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            final args = Map<String, dynamic>.from(call.arguments as Map);
            if (call.method == 'request') {
              final id = args['id'] as int;
              requestStarted.complete(id);
              return nativeCompleter.future;
            }
            if (call.method == 'cancel') {
              final id = args['id'] as int;
              cancelledIds.add(id);
              if (!nativeCompleter.isCompleted) {
                nativeCompleter.completeError(
                  PlatformException(code: 'cancelled', message: 'cancelled'),
                );
              }
              return null;
            }
            return null;
          });

      final dio = Dio()..httpClientAdapter = IosNativeHttpAdapter();
      final token = CancelToken();
      final future = dio.get<String>(
        'https://c.tieba.baidu.com/c/s/login',
        cancelToken: token,
      );

      final requestId = await requestStarted.future;
      token.cancel('user aborted');

      await expectLater(
        future,
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      );
      expect(cancelledIds, [requestId]);
    });

    test('通道缺失（MissingPluginException）时回退默认适配器并重放请求体', () async {
      // 未注册 mock handler 时，defaultBinaryMessenger 会抛出 MissingPluginException。
      final fallback = _FallbackRecorderAdapter();
      final dio = Dio()
        ..httpClientAdapter = IosNativeHttpAdapter(fallback: fallback);

      final resp = await dio.post<String>(
        'https://c.tieba.baidu.com/c/s/login',
        data: 'hello=world',
        options: Options(responseType: ResponseType.plain),
      );

      expect(resp.data, '{"ok":true}');
      expect(fallback.lastOptions?.uri.toString(), 'https://c.tieba.baidu.com/c/s/login');
      expect(utf8.decode(fallback.lastBody ?? const []), 'hello=world');
    });

    test('适配器关闭后再发请求抛出 StateError', () async {
      final fallback = _FallbackRecorderAdapter();
      final adapter = IosNativeHttpAdapter(fallback: fallback);
      adapter.close(force: true);

      expect(fallback.closed, isTrue);
      await expectLater(
        adapter.fetch(
          RequestOptions(path: 'https://c.tieba.baidu.com/c/s/login'),
          null,
          null,
        ),
        throwsStateError,
      );
    });
  });
}
