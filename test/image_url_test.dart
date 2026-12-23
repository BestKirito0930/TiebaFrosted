import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tieba_frosted/core/image_url.dart';

void main() {
  group('动图地址选取', () {
    test('looksAnimatedImageUrl 识别 .gif 与 format=gif', () {
      expect(looksAnimatedImageUrl('https://x/a.GIF'), isTrue);
      expect(looksAnimatedImageUrl('https://x/a?format=gif'), isTrue);
      expect(looksAnimatedImageUrl('https://x/a.jpg'), isFalse);
      expect(looksAnimatedImageUrl(''), isFalse);
    });

    test('pickImageUrl 动图优先于排在前面的静态首帧', () {
      expect(
        pickImageUrl([
          'https://x/big_static.webp',
          'https://x/anim.gif',
          'https://x/src.jpg',
        ]),
        'https://x/anim.gif',
      );
      // 没有动图时保持原顺序的「第一个非空」。
      expect(
        pickImageUrl(['', 'https://x/big.jpg', 'https://x/src.jpg']),
        'https://x/big.jpg',
      );
      expect(pickImageUrl(['', '']), '');
    });

    test('matchAnimatedOrigin 让原图跟着动图走', () {
      expect(
        matchAnimatedOrigin(
          display: 'https://x/anim.gif',
          origin: 'https://x/static.jpg',
          candidates: ['https://x/anim.gif', 'https://x/static.jpg'],
        ),
        'https://x/anim.gif',
      );
      expect(
        matchAnimatedOrigin(
          display: 'https://x/static.jpg',
          origin: 'https://x/origin.jpg',
          candidates: ['https://x/anim.gif'],
        ),
        'https://x/origin.jpg',
      );
      expect(
        matchAnimatedOrigin(
          display: 'https://x/anim.gif',
          origin: 'https://x/origin.gif',
          candidates: [],
        ),
        'https://x/origin.gif',
      );
    });
  });

  group('isAnimatedImageBytes', () {
    test('GIF 文件头（不论 URL 后缀）', () {
      expect(
        isAnimatedImageBytes(Uint8List.fromList('GIF89a'.codeUnits)),
        isTrue,
      );
      expect(
        isAnimatedImageBytes(Uint8List.fromList('GIF87a'.codeUnits)),
        isTrue,
      );
      expect(
        isAnimatedImageBytes(Uint8List.fromList('GIF89'.codeUnits)),
        isFalse,
      );
    });

    test('PNG 静态与 APNG 区分', () {
      // 真实的最小静态 PNG（1x1）
      final png = Uint8List.fromList(const [
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53,
        0xDE, 0x00, 0x00, 0x00, 0x0C, 0x49, 0x44, 0x41,
        0x54, 0x08, 0xD7, 0x63, 0xF8, 0xCF, 0xC0, 0x00,
        0x00, 0x03, 0x01, 0x01, 0x00, 0x18, 0xDD, 0x8D,
        0xB0, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E,
        0x44, 0xAE, 0x42, 0x60, 0x82,
      ]);
      expect(isAnimatedImageBytes(png), isFalse);

      // 把 IHDR 之后插入一个空的 acTL chunk
      final apng = BytesBuilder()
        ..add(png.sublist(0, 33))
        ..add([0x00, 0x00, 0x00, 0x08])
        ..add('acTL'.codeUnits)
        ..add(List.filled(8, 0))
        ..add(List.filled(4, 0))
        ..add(png.sublist(33));
      expect(isAnimatedImageBytes(apng.toBytes()), isTrue);
    });

    test('WebP 静态与动画区分', () {
      Uint8List riff(List<(String, List<int>)> chunks) {
        final payload = BytesBuilder();
        for (final (fourcc, data) in chunks) {
          payload.add(fourcc.codeUnits);
          final len = data.length;
          payload.add([
            len & 0xFF,
            (len >> 8) & 0xFF,
            (len >> 16) & 0xFF,
            (len >> 24) & 0xFF,
          ]);
          payload.add(data);
          if (len.isOdd) payload.addByte(0);
        }
        final body = <int>[...'WEBP'.codeUnits, ...payload.toBytes()];
        final len = body.length;
        return Uint8List.fromList([
          ...'RIFF'.codeUnits,
          len & 0xFF,
          (len >> 8) & 0xFF,
          (len >> 16) & 0xFF,
          (len >> 24) & 0xFF,
          ...body,
        ]);
      }

      final staticWebp = riff([
        ('VP8 ', [1, 2, 3, 4]),
      ]);
      expect(isAnimatedImageBytes(staticWebp), isFalse);
      final animWebp = riff([
        ('VP8X', List.filled(10, 0)),
        ('ANIM', [0, 0, 0, 0, 0, 0]),
      ]);
      expect(isAnimatedImageBytes(animWebp), isTrue);
    });
  });
}
