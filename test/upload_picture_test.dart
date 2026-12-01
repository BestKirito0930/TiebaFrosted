import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tieba_frosted/core/device.dart';
import 'package:tieba_frosted/data/api.dart';
import 'package:tieba_frosted/data/models.dart';

/// 官方 `/c/s/uploadPicture` 的真实返回（TiebaLite `UploadPictureResultBean` 同款）：
/// 驼峰 `picId` + `picInfo.originPic.{width,height}`。
const _officialBody =
    '{"error_code":"0","error_msg":"","resourceId":"9f2c512000","chunkNo":"1",'
    '"picId":"tb.1.5f2c","picInfo":{'
    '"originPic":{"width":"1200","height":"1600","type":"3",'
    '"picUrl":"http://imgsrc.baidu.com/forum/pic/item/x.jpg"},'
    '"bigPic":{"width":"960","height":"1280"},'
    '"smallPic":{"width":"240","height":"320"}}}';

class _UploadAdapter implements HttpClientAdapter {
  _UploadAdapter(this.body);

  final String body;

  /// 最近一次请求的 multipart 原文，用来断言上传参数。
  String captured = '';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final bytes = <int>[];
    if (requestStream != null) {
      await for (final chunk in requestStream) {
        bytes.addAll(chunk);
      }
    }
    // 文本部分按 UTF-8 写，解码同样用 UTF-8，中文吧名才读得出来。
    captured = utf8.decode(bytes, allowMalformed: true);
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

TiebaApi _api(_UploadAdapter adapter) => TiebaApi(
  device: TiebaDevice.ephemeral(),
  dio: Dio()..httpClientAdapter = adapter,
  credentialProvider: () => (
    bduss: '',
    stoken: '',
    tbs: '',
    uid: '',
    zid: '',
    webCookie: '',
  ),
);

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('tf_upload_'));
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  File imageFile() {
    final file = File('${tmp.path}/a.jpg');
    file.writeAsBytesSync(List<int>.filled(64, 7));
    return file;
  }

  test('官方驼峰字段解析出 picId 与 originPic 尺寸，拼出可用的 #(pic,...) 标签', () async {
    final adapter = _UploadAdapter(_officialBody);
    final result = await _api(
      adapter,
    ).uploadPicture(file: imageFile(), forumName: '原神', width: 1200, height: 1600);

    expect(result.picId, 'tb.1.5f2c');
    expect(result.width, 1200);
    expect(result.height, 1600);
    expect(result.insertTag, '#(pic,tb.1.5f2c,1200,1600)');
  });

  test('上传请求带的是真实宽高与 chunk 分片', () async {
    final adapter = _UploadAdapter(_officialBody);
    await _api(
      adapter,
    ).uploadPicture(file: imageFile(), forumName: '原神', width: 1200, height: 1600);

    expect(adapter.captured, contains('name="width"\r\n\r\n1200'));
    expect(adapter.captured, contains('name="height"\r\n\r\n1600'));
    expect(adapter.captured, contains('name="forum_name"\r\n\r\n原神'));
    expect(adapter.captured, contains('name="chunk"; filename="file"'));
  });

  test('老接口的 pic_id / origin_pic 也认', () async {
    final adapter = _UploadAdapter(
      '{"error_code":"0","pic_id":"legacy-1",'
      '"origin_pic":{"width":"800","height":"600"}}',
    );
    final result = await _api(
      adapter,
    ).uploadPicture(file: imageFile(), forumName: '原神');

    expect(result.picId, 'legacy-1');
    expect(result.width, 800);
    expect(result.height, 600);
    expect(result.insertTag, '#(pic,legacy-1,800,600)');
  });

  test('响应里没有任何 picId 时明确报错，不吞成空标签', () async {
    final adapter = _UploadAdapter('{"error_code":"0","error_msg":""}');
    await expectLater(
      _api(adapter).uploadPicture(file: imageFile(), forumName: '原神'),
      throwsA(isA<TiebaApiException>()),
    );
  });
}
