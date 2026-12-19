import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tieba_frosted/data/image_cache.dart';
import 'package:tieba_frosted/ui/widgets/remote_image.dart';

class _PendingAdapter implements HttpClientAdapter {
  final Completer<ResponseBody> _gate = Completer<ResponseBody>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _gate.future;

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('RemoteImage 在换图等待新帧期间保留 gaplessPlayback 的旧帧', (tester) async {
    TiebaImageCache.instance.configure(
      dio: Dio()..httpClientAdapter = _PendingAdapter(),
    );

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: RemoteImage(
          url: 'https://example.com/thumb.png',
          fit: BoxFit.contain,
          resizeCache: false,
          transparentPlaceholder: true,
          fadeIn: false,
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    const oldFrame = SizedBox(key: ValueKey('old-frame'));
    // frame == null 时新图还没解出第一帧；旧帧必须继续作为占位子节点被画出来，
    // 不能被透明占位顶掉（看图页双击放大换原图时那就是闪一下黑）。
    final built = image.frameBuilder!(
      tester.element(find.byType(Image)),
      oldFrame,
      null,
      false,
    );
    expect(built, isA<ColoredBox>());
    expect((built as ColoredBox).child, same(oldFrame));
  });
}
