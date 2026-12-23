import 'dart:async';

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
import 'package:tieba_frosted/ui/theme.dart';
import 'package:tieba_frosted/ui/widgets/remote_image.dart';

const _images = [
  RichImageNode(
    url: '',
    originUrl: 'https://example.com/origin.jpg',
    width: 300,
    height: 200,
  ),
  RichImageNode(url: '', originUrl: '', width: 300, height: 200),
];

/// 1:6 的长图：查看器开场按 [longImageAutoScale] 自动放大到 3×。
const _longImages = [
  RichImageNode(
    url: '',
    originUrl: 'https://example.com/long.jpg',
    width: 300,
    height: 1800,
  ),
];

/// 三张普通图，用来验证「按传入顺序连翻」。
const _threeImages = [
  RichImageNode(url: '', originUrl: '', width: 300, height: 200),
  RichImageNode(url: '', originUrl: '', width: 300, height: 200),
  RichImageNode(url: '', originUrl: '', width: 300, height: 200),
];

/// 把看图页压在一个两层 Navigator 上，这样下拉关闭能真的 pop 掉这页。
Future<void> _pumpViewer(
  WidgetTester tester, {
  List<RichImageNode> images = _images,
  int initialIndex = 0,
  bool hasMore = false,
  ImageBatchLoader? onLoadMore,
}) async {
  SharedPreferences.setMockInitialValues({});
  final settings = FrostedSettings(await SharedPreferences.getInstance());
  final base = frostedTheme(
    brightness: Brightness.light,
    accentArgb: defaultAccent.toARGB32(),
  );
  await tester.binding.setSurfaceSize(const Size(400, 800));
  await tester.pumpWidget(
    ChangeNotifierProvider<FrostedSettings>.value(
      value: settings,
      child: Provider<MediaSaver>.value(
        value: MediaSaver(Dio()),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(400, 800)),
            child: Theme(
              data: base,
              child: Navigator(
                onGenerateRoute: (_) => PageRouteBuilder<dynamic>(
                  pageBuilder: (_, _, _) => const SizedBox.expand(),
                ),
                onGenerateInitialRoutes: (_, _) => <Route<dynamic>>[
                  PageRouteBuilder<dynamic>(
                    pageBuilder: (_, _, _) => const SizedBox.expand(),
                  ),
                  PageRouteBuilder<dynamic>(
                    pageBuilder: (_, _, _) => ImageViewerPage(
                      images: images,
                      initialIndex: initialIndex,
                      hasMore: hasMore,
                      onLoadMore: onLoadMore,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

InteractiveViewer _viewer(WidgetTester tester) =>
    tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).last);

PageController _pager(WidgetTester tester) =>
    tester.widget<PageView>(find.byType(PageView).last).controller!;

Future<void> _doubleTap(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump(const Duration(milliseconds: 80));
  await tester.tapAt(at);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('双指放大并锁住翻页', (tester) async {
    await _pumpViewer(tester);
    final viewer = find.byType(InteractiveViewer).last;
    final controller = _viewer(tester).transformationController!;
    final center = tester.getCenter(viewer);

    final first = await tester.startGesture(center - const Offset(40, 0));
    final second = await tester.startGesture(center + const Offset(40, 0));
    await tester.pump();
    await first.moveBy(const Offset(-60, -30));
    await second.moveBy(const Offset(60, 30));
    await tester.pump();

    expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.2));
    expect(find.textContaining('×'), findsNothing, reason: '不再显示放大倍数');
    expect(_pager(tester).page, 0);

    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.2));
  });

  testWidgets('双击放大到 2.4x 并自动换原图，再双击复原', (tester) async {
    await _pumpViewer(tester);
    final controller = _viewer(tester).transformationController!;
    final center = tester.getCenter(find.byType(InteractiveViewer).last);

    await _doubleTap(tester, center);
    expect(
      controller.value.getMaxScaleOnAxis(),
      closeTo(2.4, 0.01),
    );
    expect(
      tester
          .widgetList<RemoteImage>(find.byType(RemoteImage))
          .map((img) => img.url),
      contains('https://example.com/origin.jpg'),
    );

    await _doubleTap(tester, center);
    expect(controller.value.getMaxScaleOnAxis(), closeTo(1.0, 0.001));
  });

  testWidgets('竖向捏合也能放大，不会被下拉关闭抢走', (tester) async {
    await _pumpViewer(tester);
    final viewer = find.byType(InteractiveViewer).last;
    final controller = _viewer(tester).transformationController!;
    final center = tester.getCenter(viewer);

    final top = await tester.startGesture(center - const Offset(0, 60));
    final bottom = await tester.startGesture(center + const Offset(0, 60));
    await tester.pump();
    await top.moveBy(const Offset(0, -70));
    await bottom.moveBy(const Offset(0, 70));
    await tester.pump();

    expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.2));
    expect(find.byType(ImageViewerPage), findsOneWidget);
    await top.up();
    await bottom.up();
    await tester.pumpAndSettle();
    expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.2));
  });

  testWidgets('第一根手指先移动、第二根后落下也能捏合', (tester) async {
    await _pumpViewer(tester);
    final viewer = find.byType(InteractiveViewer).last;
    final controller = _viewer(tester).transformationController!;
    final center = tester.getCenter(viewer);

    final first = await tester.startGesture(center - const Offset(50, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await first.moveBy(const Offset(0, -30));
    await tester.pump(const Duration(milliseconds: 16));
    final second = await tester.startGesture(center + const Offset(50, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await first.moveBy(const Offset(-50, -30));
    await second.moveBy(const Offset(50, 30));
    await tester.pump();

    expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.1));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
  });

  testWidgets('第一根手指先横向移动、第二根后落下也能捏合', (tester) async {
    await _pumpViewer(tester);
    final viewer = find.byType(InteractiveViewer).last;
    final controller = _viewer(tester).transformationController!;
    final center = tester.getCenter(viewer);

    final first = await tester.startGesture(center - const Offset(20, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await first.moveBy(const Offset(-30, 0));
    await tester.pump(const Duration(milliseconds: 16));
    final second = await tester.startGesture(center + const Offset(50, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await first.moveBy(const Offset(-50, 0));
    await second.moveBy(const Offset(50, 0));
    await tester.pump();

    expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.2));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    expect(_pager(tester).page, closeTo(0, 0.001));
  });

  testWidgets('未放大时横滑翻页、上下拖关闭看图页', (tester) async {
    await _pumpViewer(tester);

    await tester.drag(
      find.byType(InteractiveViewer).last,
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(_pager(tester).page, 1);

    await tester.drag(
      find.byType(InteractiveViewer).last,
      const Offset(0, 200),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewerPage), findsNothing);
  });

  testWidgets('轻扫约六分之一屏宽即可翻到下一张（issue #38-3）', (tester) async {
    await _pumpViewer(tester, images: _threeImages);
    expect(_pager(tester).page, 0);

    // 400 宽画布上滑 64px（16%），旧阈值 25%（100px）不会翻页。
    await tester.drag(
      find.byType(InteractiveViewer).last,
      const Offset(-64, 0),
    );
    await tester.pumpAndSettle();
    expect(_pager(tester).page, 1);

    await tester.drag(
      find.byType(InteractiveViewer).last,
      const Offset(64, 0),
    );
    await tester.pumpAndSettle();
    expect(_pager(tester).page, 0);
  });

  testWidgets('按传入顺序连翻，初始页落在点开的那张', (tester) async {
    await _pumpViewer(tester, images: _threeImages, initialIndex: 1);
    await tester.pumpAndSettle();
    expect(_pager(tester).page, 1, reason: '从点开的那张开始');

    final viewer = find.byType(InteractiveViewer).last;
    await tester.drag(viewer, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(_pager(tester).page, 2, reason: '左滑看下一张');

    await tester.drag(viewer, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(_pager(tester).page, 1, reason: '右滑回上一张');
  });

  testWidgets('长图放大后竖向拖动按 1.6 倍加权，横滑不漂移也不翻页', (tester) async {
    await _pumpViewer(tester, images: _longImages);
    await tester.pumpAndSettle();

    final viewer = find.byType(InteractiveViewer).last;
    final controller = _viewer(tester).transformationController!;
    // 1:6 的长图开场铺满画布宽度：400 / (800 × 1/6) = 3×
    expect(controller.value.getMaxScaleOnAxis(), closeTo(3.0, 0.001));
    expect(controller.value.getTranslation().y, closeTo(0, 0.001));

    await tester.drag(viewer, const Offset(0, -100));
    await tester.pumpAndSettle();

    final translation = controller.value.getTranslation();
    expect(translation.y, closeTo(-160, 1), reason: '竖向位移按 1.6 倍权重走');
    expect(
      translation.x,
      closeTo(-400, 1),
      reason: '铺满宽度后横向锁死，竖向阅读不会左右漂移',
    );
    expect(_pager(tester).page, 0);
    expect(
      find.byType(ImageViewerPage),
      findsOneWidget,
      reason: '放大态竖向拖动只平移，不触发下拉关闭',
    );

    // 反向拖回顶部后再多拉，图片也不会被拖出画布
    await tester.drag(viewer, const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(controller.value.getTranslation().y, closeTo(0, 1));
  });

  testWidgets('普通图放大后竖向不出留白，横向仍可拖动', (tester) async {
    await _pumpViewer(tester);
    final viewer = find.byType(InteractiveViewer).last;
    final controller = _viewer(tester).transformationController!;
    await _doubleTap(tester, tester.getCenter(viewer));

    final before = controller.value.getTranslation();
    await tester.drag(viewer, const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(
      controller.value.getTranslation().y,
      closeTo(before.y, 0.5),
      reason: '2.4× 时整张图高度仍在一屏内，竖向锁居中',
    );

    final x0 = controller.value.getTranslation().x;
    await tester.drag(viewer, const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(controller.value.getTranslation().x, lessThan(x0 - 30));
  });

  testWidgets('长图自动放大时可右滑/左滑切换到其余楼层的图片', (tester) async {
    const mixed = [
      RichImageNode(url: '', originUrl: '', width: 300, height: 200),
      RichImageNode(
        url: '',
        originUrl: 'https://example.com/long.jpg',
        width: 300,
        height: 1800,
      ),
      RichImageNode(url: '', originUrl: '', width: 300, height: 200),
    ];
    await _pumpViewer(tester, images: mixed, initialIndex: 1);
    await tester.pumpAndSettle();

    final controller = _viewer(tester).transformationController!;
    expect(controller.value.getMaxScaleOnAxis(), closeTo(3.0, 0.001));
    expect(_pager(tester).page, closeTo(1, 0.001));

    // 长图放大态直接右滑，应顺利切回上一楼层的图片（index 0）。
    await tester.drag(
      find.byType(InteractiveViewer).last,
      const Offset(300, 0),
    );
    await tester.pumpAndSettle();
    expect(_pager(tester).page, closeTo(0, 0.001), reason: '长图放大时应能右滑回上一张');

    // 从普通图左滑回长图（index 1），不应被相邻长图自动放大打断。
    await tester.drag(
      find.byType(InteractiveViewer).last,
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(_pager(tester).page, closeTo(1, 0.001));

    // 长图放大态继续左滑，应顺利切到下一楼层的图片（index 2）。
    await tester.drag(
      find.byType(InteractiveViewer).last,
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(_pager(tester).page, closeTo(2, 0.001), reason: '长图放大时应能左滑看下一张');
  });

  testWidgets('长图进一步放大超出屏宽时，向右拖到左边缘后可继续右滑翻页', (tester) async {
    const mixed = [
      RichImageNode(url: '', originUrl: '', width: 300, height: 200),
      RichImageNode(
        url: '',
        originUrl: 'https://example.com/long.jpg',
        width: 300,
        height: 1800,
      ),
    ];
    await _pumpViewer(tester, images: mixed, initialIndex: 1);
    await tester.pumpAndSettle();

    // 手动把 1:6 长图放大到 6x（宽度 800 > 屏宽 400），居中在 x = -1000（左边缘 -800）。
    final controller = _viewer(tester).transformationController!;
    controller.value = Matrix4.identity()
      ..translateByDouble(-1000, 0, 0, 1)
      ..scaleByDouble(6.0, 6.0, 1.0, 1.0);
    await tester.pump();

    // 先向右滑到左边缘（未满翻页距离前只平移图片）。
    await tester.drag(
      find.byType(InteractiveViewer).last,
      const Offset(180, 0),
    );
    await tester.pumpAndSettle();
    expect(_pager(tester).page, closeTo(1, 0.001));
    expect(controller.value.getTranslation().x, closeTo(-820, 5));

    // 再向右滑越过左边缘，平滑翻回上一楼层图片（index 0）。
    await tester.drag(
      find.byType(InteractiveViewer).last,
      const Offset(300, 0),
    );
    await tester.pumpAndSettle();
    expect(_pager(tester).page, closeTo(0, 0.001));
  });

  testWidgets('滑到末尾自动加载后续图片，没有更多后不再请求', (tester) async {
    var calls = 0;
    const more = RichImageNode(url: '', originUrl: '', width: 300, height: 200);
    await _pumpViewer(
      tester,
      images: _threeImages,
      initialIndex: 2,
      hasMore: true,
      onLoadMore: () async {
        calls++;
        return (images: const [more], hasMore: false);
      },
    );
    await tester.pumpAndSettle();

    // 打开就停在最后一张：预取一次，后面接上第 4 张。
    expect(calls, 1);
    expect(find.text('3 / 4'), findsOneWidget);

    await tester.drag(
      find.byType(InteractiveViewer).last,
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(_pager(tester).page, 3);
    expect(find.text('4 / 4'), findsOneWidget);
    expect(calls, 1, reason: '加载器说没有了就不再追问');
  });

  testWidgets('末尾加载页在等待时给出提示', (tester) async {
    final pending = Completer<({List<RichImageNode> images, bool hasMore})>();
    await _pumpViewer(
      tester,
      images: _images,
      initialIndex: 1,
      hasMore: true,
      onLoadMore: () => pending.future,
    );
    await tester.pump();

    await tester.drag(
      find.byType(InteractiveViewer).last,
      const Offset(-300, 0),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('正在加载后面的图片…'), findsOneWidget);

    pending.complete((
      images: const [RichImageNode(url: '', originUrl: '')],
      hasMore: false,
    ));
    await tester.pumpAndSettle();
    expect(find.text('正在加载后面的图片…'), findsNothing);
  });
}
