import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// iOS 原生 `URLSession` 通道返回的结构化网络异常。
class IosNativeHttpException implements Exception {
  const IosNativeHttpException({
    required this.code,
    required this.message,
    this.host = '',
    this.osErrorCode,
  });

  final String code;
  final String message;
  final String host;
  final int? osErrorCode;

  @override
  String toString() {
    final detail = osErrorCode == null ? code : '$code($osErrorCode)';
    if (host.isEmpty) return 'IosNativeHttpException[$detail]: $message';
    return 'IosNativeHttpException[$detail, $host]: $message';
  }
}

/// 为 `Dio` 选择当前平台最合适的底层传输适配器。
///
/// iOS 走系统 `URLSession`（`frosted/http` 通道），与 `WKWebView` 共享同一套
/// 原生网络栈（系统代理/PAC、国行无线数据授权、IPv6/NAT64、系统证书库）；
/// 其它平台沿用 `Dio` 默认适配器。
HttpClientAdapter createFrostedHttpAdapter({
  bool? useIosNative,
  MethodChannel? channel,
  HttpClientAdapter? fallback,
}) {
  final ios = useIosNative ?? (!kIsWeb && Platform.isIOS);
  if (ios) {
    return IosNativeHttpAdapter(channel: channel, fallback: fallback);
  }
  return HttpClientAdapter();
}

/// 基于 iOS 原生 `URLSession`（`frosted/http` MethodChannel）的 `Dio` 适配器。
class IosNativeHttpAdapter implements HttpClientAdapter {
  IosNativeHttpAdapter({
    MethodChannel? channel,
    HttpClientAdapter? fallback,
  }) : _channel = channel ?? defaultChannel,
       _fallback = fallback;

  static const MethodChannel defaultChannel = MethodChannel('frosted/http');
  static const Duration _defaultTimeout = Duration(seconds: 30);
  static const Duration _channelSafetyGrace = Duration(seconds: 5);

  final MethodChannel _channel;
  HttpClientAdapter? _fallback;
  int _nextRequestId = 1;
  bool _closed = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (_closed) {
      throw StateError(
        "Can't establish connection after the adapter was closed.",
      );
    }

    final bodyBytes = await _collectRequestBody(options, requestStream);
    final requestId = _nextRequestId++;
    final nativeTimeout = _resolveNativeTimeout(options);
    final headers = _serializeHeaders(options.headers);

    var completed = false;
    var cancelled = false;
    if (cancelFuture != null) {
      unawaited(
        cancelFuture.whenComplete(() {
          cancelled = true;
          if (!completed) {
            unawaited(_cancelNative(requestId));
          }
        }),
      );
    }

    if (cancelled) {
      throw DioException.requestCancelled(
        requestOptions: options,
        reason: 'Request cancelled before dispatch',
      );
    }

    try {
      final raw = await _channel
          .invokeMapMethod<String, dynamic>('request', {
            'id': requestId,
            'method': options.method,
            'url': options.uri.toString(),
            'headers': headers,
            if (bodyBytes != null && bodyBytes.isNotEmpty) 'body': bodyBytes,
            'timeoutMs': nativeTimeout.inMilliseconds,
            'followRedirects': options.followRedirects,
            'maxRedirects': options.maxRedirects,
          })
          .timeout(
            nativeTimeout + _channelSafetyGrace,
            onTimeout: () {
              unawaited(_cancelNative(requestId));
              throw DioException.connectionTimeout(
                timeout: options.connectTimeout ?? nativeTimeout,
                requestOptions: options,
                error: IosNativeHttpException(
                  code: 'timeout',
                  message: 'iOS 原生网络请求超时',
                  host: options.uri.host,
                ),
              );
            },
          );
      completed = true;

      if (raw == null) {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'iOS 原生网络层返回空结果',
          error: IosNativeHttpException(
            code: 'connection_error',
            message: 'iOS 原生网络层返回空结果',
            host: options.uri.host,
          ),
        );
      }

      return _buildResponseBody(raw);
    } on MissingPluginException {
      completed = true;
      final adapter = _fallback ??= HttpClientAdapter();
      final replayStream = bodyBytes == null
          ? null
          : Stream<Uint8List>.value(bodyBytes);
      return adapter.fetch(options, replayStream, cancelFuture);
    } on PlatformException catch (e) {
      completed = true;
      throw _mapPlatformException(e, options, nativeTimeout);
    } finally {
      completed = true;
    }
  }

  @override
  void close({bool force = false}) {
    _closed = true;
    _fallback?.close(force: force);
  }

  Future<void> _cancelNative(int requestId) async {
    try {
      await _channel.invokeMethod<void>('cancel', {'id': requestId});
    } on Object {
      // 忽略取消时的竞态或通道已关闭异常
    }
  }

  static Future<Uint8List?> _collectRequestBody(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
  ) async {
    if (requestStream == null) return null;
    final builder = BytesBuilder(copy: false);
    final sendTimeout = options.sendTimeout;
    Future<void> drain() async {
      await for (final chunk in requestStream) {
        builder.add(chunk);
      }
    }

    if (sendTimeout != null && sendTimeout > Duration.zero) {
      await drain().timeout(
        sendTimeout,
        onTimeout: () {
          throw DioException.sendTimeout(
            timeout: sendTimeout,
            requestOptions: options,
          );
        },
      );
    } else {
      await drain();
    }
    return builder.takeBytes();
  }

  static Duration _resolveNativeTimeout(RequestOptions options) {
    final candidates = <Duration>[
      if (options.connectTimeout != null &&
          options.connectTimeout! > Duration.zero)
        options.connectTimeout!,
      if (options.receiveTimeout != null &&
          options.receiveTimeout! > Duration.zero)
        options.receiveTimeout!,
      if (options.sendTimeout != null && options.sendTimeout! > Duration.zero)
        options.sendTimeout!,
    ];
    if (candidates.isEmpty) return _defaultTimeout;
    candidates.sort();
    return candidates.last;
  }

  static Map<String, Object> _serializeHeaders(Map<String, dynamic> raw) {
    final out = <String, Object>{};
    raw.forEach((key, value) {
      if (value == null) return;
      if (value is List) {
        final list = <String>[
          for (final item in value)
            if (item != null) item.toString(),
        ];
        if (list.isNotEmpty) out[key] = list;
      } else {
        out[key] = value.toString();
      }
    });
    return out;
  }

  static ResponseBody _buildResponseBody(Map<String, dynamic> raw) {
    final statusCode = (raw['statusCode'] as num?)?.toInt() ?? 0;
    final reasonPhrase = raw['reasonPhrase'] as String?;
    final isRedirect = raw['isRedirect'] as bool? ?? false;
    final body = _asBytes(raw['body']);
    final headers = _parseHeaders(raw['headers']);
    final redirects = _parseRedirects(raw['redirects']);

    return ResponseBody(
      Stream<Uint8List>.value(body),
      statusCode,
      statusMessage: reasonPhrase,
      isRedirect: isRedirect,
      redirects: redirects,
      headers: headers,
    );
  }

  static Uint8List _asBytes(Object? raw) {
    if (raw is Uint8List) return raw;
    if (raw is List<int>) return Uint8List.fromList(raw);
    if (raw is List) {
      return Uint8List.fromList([
        for (final item in raw)
          if (item is num) item.toInt(),
      ]);
    }
    return Uint8List(0);
  }

  static Map<String, List<String>> _parseHeaders(Object? raw) {
    if (raw is! Map) return {};
    final headers = <String, List<String>>{};
    raw.forEach((key, value) {
      final k = key.toString().toLowerCase();
      if (value is List) {
        headers[k] = [
          for (final item in value)
            if (item != null) item.toString(),
        ];
      } else if (value != null) {
        headers[k] = [value.toString()];
      }
    });
    return headers;
  }

  static List<RedirectRecord> _parseRedirects(Object? raw) {
    if (raw is! List) return const [];
    final out = <RedirectRecord>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final statusCode = (item['statusCode'] as num?)?.toInt() ?? 302;
      final method = item['method']?.toString() ?? 'GET';
      final locationStr = item['location']?.toString() ?? '';
      final uri = Uri.tryParse(locationStr);
      if (uri == null) continue;
      out.add(RedirectRecord(statusCode, method, uri));
    }
    return out;
  }

  static DioException _mapPlatformException(
    PlatformException e,
    RequestOptions options,
    Duration nativeTimeout,
  ) {
    final host = options.uri.host;
    final message = (e.message != null && e.message!.trim().isNotEmpty)
        ? e.message!.trim()
        : e.code;
    int? osErrorCode;
    final details = e.details;
    if (details is Map) {
      final rawCode = details['code'];
      if (rawCode is num) osErrorCode = rawCode.toInt();
    }
    final nativeError = IosNativeHttpException(
      code: e.code,
      message: message,
      host: host,
      osErrorCode: osErrorCode,
    );

    return switch (e.code) {
      'timeout' => DioException.connectionTimeout(
        timeout: options.connectTimeout ?? nativeTimeout,
        requestOptions: options,
        error: nativeError,
      ),
      'cancelled' => DioException.requestCancelled(
        requestOptions: options,
        reason: nativeError,
      ),
      'bad_certificate' => DioException.badCertificate(
        requestOptions: options,
        error: nativeError,
      ),
      _ => DioException.connectionError(
        requestOptions: options,
        reason: message,
        error: nativeError,
      ),
    };
  }
}
