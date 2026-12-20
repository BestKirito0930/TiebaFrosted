import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tieba_frosted/core/html_text.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/ui/pages/image_viewer_page.dart';
import 'package:tieba_frosted/ui/pages/video_page.dart';
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/video_seek_bar.dart';

class _RecordingMediaSaver extends MediaSaver {
  _RecordingMediaSaver() : super(Dio());

  final List<String> savedUrls = [];

  @override
  Future<String> saveImageFromUrl(String url, {String? fileName}) async {
    savedUrls.add(url);
    return '/saved/${savedUrls.length}.jpg';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('看图批量保存', () {
    testWidgets('多图时显示保存全部按钮并逐张保存去重后的原图地址', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settings = FrostedSettings(prefs);
      final saver = _RecordingMediaSaver();

      const imgs = [
        RichImageNode(
          url: 'https://img.example/1_s.jpg',
          originUrl: 'https://img.example/1_o.jpg',
        ),
        RichImageNode(
          url: 'https://img.example/2_s.jpg',
          originUrl: 'https://img.example/2_o.jpg',
        ),
        RichImageNode(
          url: 'https://img.example/1_s.jpg',
          originUrl: 'https://img.example/1_o.jpg', // 重复 URL 应去重
        ),
      ];

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settings),
            Provider<MediaSaver>.value(value: saver),
          ],
          child: PrismApp(
            theme: frostedTheme(
              brightness: Brightness.light,
              accentArgb: defaultAccent.toARGB32(),
            ),
            darkTheme: frostedTheme(
              brightness: Brightness.dark,
              accentArgb: defaultAccent.toARGB32(),
            ),
            builder: (context, child) => ViewScope(
              size: MediaQuery.sizeOf(context),
              isMobile: true,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const ImageViewerPage(images: imgs),
          ),
        ),
      );
      await tester.pump();

      final saveAllBtn = find.byKey(const ValueKey('viewer-save-all-button'));
      expect(saveAllBtn, findsOneWidget);

      await tester.tap(saveAllBtn);
      await tester.pump();
      await tester.pump();

      expect(
        saver.savedUrls,
        equals([
          'https://img.example/1_o.jpg',
          'https://img.example/2_o.jpg',
        ]),
      );
    });
  });

  group('视频播放器工具与进度条', () {
    test('倍速格式化与长按临时倍速计算正确', () {
      expect(formatVideoRate(1.0), equals('1.0x'));
      expect(formatVideoRate(1.25), equals('1.25x'));
      expect(videoLongPressBoostRate(1.0), equals(2.0));
      expect(videoLongPressBoostRate(1.5), equals(2.0));
      expect(videoLongPressBoostRate(2.0), equals(3.0));
    });

    testWidgets('VideoSeekBar 点击轨道触发对应比例跳转', (tester) async {
      Duration? seeked;
      bool? scrubbing;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 200,
              child: VideoSeekBar(
                position: Duration.zero,
                duration: const Duration(seconds: 100),
                onSeek: (d) => seeked = d,
                onScrubChanged: (v) => scrubbing = v,
              ),
            ),
          ),
        ),
      );

      final rect = tester.getRect(find.byType(VideoSeekBar));
      await tester.tapAt(Offset(rect.left + rect.width * 0.5, rect.center.dy));
      await tester.pump();

      expect(seeked, isNotNull);
      expect(seeked!.inSeconds, closeTo(50, 2));
      expect(scrubbing, isFalse);
    });
  });
}
