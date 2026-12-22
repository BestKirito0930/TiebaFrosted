
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba_frosted/app.dart';
import 'package:tieba_frosted/core/device.dart';
import 'package:tieba_frosted/data/api.dart';
import 'package:tieba_frosted/data/cookie_vault.dart';
import 'package:tieba_frosted/data/local_db.dart';
import 'package:tieba_frosted/data/media_saver.dart';
import 'package:tieba_frosted/data/repo.dart';
import 'package:tieba_frosted/data/settings.dart';
import 'package:tieba_frosted/data/store.dart';
import 'package:tieba_frosted/data/tab_cache.dart';
import 'package:tieba_frosted/data/updater.dart';
import 'package:tieba_frosted/ui/pages/home_page.dart';

class _EmptyAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromBytes(const [0x12, 0x00], 200);
  }

  @override
  void close({bool force = false}) {}
}

/// 起一个真实的应用外壳（和 `tablet_layout_test.dart` 同一套装置）。
///
/// widget 测试的 `defaultTargetPlatform` 默认是 android，桌面形态得由调用方
/// 显式改——改完必须在**测试体结束前**还原，否则 `debugAssertAllFoundationVarsUnset`
/// 会判这个测试脏。统一走 [_withPlatform] 就不用每处都记得。
Future<void> _pumpApp(WidgetTester tester, Size size) async {
  TabSnapshotCache.instance.configureForTesting(() async => null);
  SharedPreferences.setMockInitialValues({'v2_welcome_shown': true});
  final prefs = await SharedPreferences.getInstance();
  final settings = FrostedSettings(prefs);
  final db = LocalDb.inMemory();
  final store = FrostedStore(db: db, prefs: prefs, cookies: CookieVault());
  await store.init();
  final dio = Dio()..httpClientAdapter = _EmptyAdapter();
  final api = TiebaApi(
    device: TiebaDevice.ephemeral(),
    dio: dio,
    credentialProvider: () => (
      bduss: store.bduss,
      stoken: store.stoken,
      tbs: store.tbs,
      uid: store.uid,
      zid: store.zid,
      webCookie: store.webCookie,
    ),
  );
  final mediaSaver = MediaSaver(api.rawDio);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    TiebaFrostedApp(
      settings: settings,
      store: store,
      db: db,
      mediaSaver: mediaSaver,
      repo: TiebaRepo(
        api: api,
        store: store,
        settings: settings,
        db: db,
        mediaSaver: mediaSaver,
      ),
      updater: FrostedUpdater(prefs),
    ),
  );
  await tester.pumpAndSettle();
}

/// 在指定平台口径下跑完一个测试体，结束时一定还原 `defaultTargetPlatform`。
Future<void> _withPlatform(
  TargetPlatform platform,
  Future<void> Function() body,
) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

BuildContext _homeContext(WidgetTester tester) =>
    tester.element(find.byType(HomePage, skipOffstage: false));

bool _isMobileView(WidgetTester tester) =>
    ViewScope.isMobileOf(_homeContext(tester), listen: false);

/// 离首页最近的那层 [ScrollConfiguration]，也就是真正管列表滚动的那一个。
ScrollBehavior _scrollBehaviorAboveHome(WidgetTester tester) {
  ScrollBehavior? behavior;
  _homeContext(tester).visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is ScrollConfiguration) {
      behavior = widget.behavior;
      return false;
    }
    return true;
  });
  return behavior!;
}

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TabSnapshotCache.instance.configureForTesting(null);
  });

  group('桌面形态判定', () {
    test('windows / linux / macOS 算桌面，android / iOS 不算', () {
      for (final platform in const [
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(frostedIsDesktop, isTrue, reason: '$platform 应算桌面');
      }
      for (final platform in const [
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.fuchsia,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(frostedIsDesktop, isFalse, reason: '$platform 不该算桌面');
      }
    });
  });

  group('桌面模式不变量', () {
    testWidgets('1280×720：侧栏 + 双栏，且 ViewScope 不再是手机口径', (tester) async {
      await _withPlatform(TargetPlatform.windows, () async {
        await _pumpApp(tester, const Size(1280, 720));

        expect(find.byType(NavigationSidebar), findsOneWidget, reason: '桌面应有侧栏');
        expect(find.byType(TwoPaneScaffold), findsOneWidget, reason: '1280 宽应开双栏');
        expect(find.byType(NavigationDock), findsNothing, reason: '桌面不该有底栏');
        expect(
          _isMobileView(tester),
          isFalse,
          reason: 'ViewScope.isMobile 必须为 false，否则弹窗会走全屏 sheet',
        );
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('900×600：宽窗仍按平板（侧栏 + 双栏）', (tester) async {
      await _withPlatform(TargetPlatform.windows, () async {
        await _pumpApp(tester, const Size(900, 600));

        expect(find.byType(NavigationSidebar), findsOneWidget);
        expect(find.byType(NavigationDock), findsNothing);
        expect(find.byType(TwoPaneScaffold), findsOneWidget);
        expect(_isMobileView(tester), isFalse);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('700×500：宽度够 700 → 侧栏在，但不够 720 → 不开双栏', (tester) async {
      await _withPlatform(TargetPlatform.windows, () async {
        await _pumpApp(tester, const Size(700, 500));

        expect(find.byType(NavigationSidebar), findsOneWidget);
        expect(find.byType(NavigationDock), findsNothing);
        expect(find.byType(TwoPaneScaffold), findsNothing);
        expect(_isMobileView(tester), isFalse);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('560×900：窗口拉窄到手机宽度 → 底栏 + 手机弹窗口径', (tester) async {
      await _withPlatform(TargetPlatform.windows, () async {
        await _pumpApp(tester, const Size(560, 900));

        expect(find.byType(NavigationDock), findsOneWidget, reason: '窄窗应是底栏');
        expect(find.byType(NavigationSidebar), findsNothing);
        expect(find.byType(TwoPaneScaffold), findsNothing);
        // 缩到手机宽度后，弹窗/顶栏也该按手机走。
        expect(_isMobileView(tester), isTrue);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('桌面缩到手机尺寸（412×915）与真机手机形态一致', (tester) async {
      await _withPlatform(TargetPlatform.windows, () async {
        await _pumpApp(tester, const Size(412, 915));

        final page = tester.getRect(find.byType(HomePage, skipOffstage: false));
        expect(page.left, 0, reason: '手机布局下内容铺满，没有被侧栏或内容列挤');
        expect(page.width, 412);
        expect(find.byType(NavigationDock), findsOneWidget);
        expect(find.byType(NavigationSidebar), findsNothing);
        expect(_isMobileView(tester), isTrue);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('桌面用 BaseScrollBehavior：鼠标可拖、滚动条常显', (tester) async {
      await _withPlatform(TargetPlatform.windows, () async {
        await _pumpApp(tester, const Size(1280, 720));

        final behavior = _scrollBehaviorAboveHome(tester);
        expect(
          behavior,
          isA<BaseScrollBehavior>(),
          reason: '桌面必须走 prism_ui 的 BaseScrollBehavior',
        );
        expect(
          behavior.dragDevices,
          contains(PointerDeviceKind.mouse),
          reason: '不含 mouse 的话滚轮能滚、按住拖动不滚',
        );
        expect(
          (behavior as BaseScrollBehavior).showScrollbar(
            _homeContext(tester),
          ),
          isTrue,
          reason: '桌面要显示滚动条',
        );
      });
    });
  });

  group('手机口径不受桌面改动影响', () {
    testWidgets('412×915：仍然是手机 —— 底栏在、无侧栏、isMobile 为 true', (tester) async {
      await _withPlatform(TargetPlatform.android, () async {
        await _pumpApp(tester, const Size(412, 915));

        expect(find.byType(NavigationDock), findsOneWidget);
        expect(find.byType(NavigationSidebar), findsNothing);
        expect(find.byType(TwoPaneScaffold), findsNothing);
        expect(_isMobileView(tester), isTrue);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('手机仍用项目自带滚动行为（关 overscroll、Clamping）', (tester) async {
      await _withPlatform(TargetPlatform.android, () async {
        await _pumpApp(tester, const Size(412, 915));

        final behavior = _scrollBehaviorAboveHome(tester);
        expect(
          behavior,
          isNot(isA<BaseScrollBehavior>()),
          reason: '手机上不该换成桌面那套滚动行为',
        );
        expect(
          behavior.getScrollPhysics(_homeContext(tester)),
          isA<ClampingScrollPhysics>(),
        );
      });
    });

    testWidgets('平板（android + 大屏）也仍是手机口径的弹窗', (tester) async {
      await _withPlatform(TargetPlatform.android, () async {
        await _pumpApp(tester, const Size(1280, 800));

        expect(find.byType(NavigationSidebar), findsOneWidget);
        expect(find.byType(TwoPaneScaffold), findsOneWidget);
        expect(
          _isMobileView(tester),
          isTrue,
          reason: '平板是触屏大屏，不是桌面，弹窗口径不该变',
        );
      });
    });
  });
}
