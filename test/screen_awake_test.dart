import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tieba_frosted/data/native_channels.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('frosted/screen');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('播放视频时按开关同步系统保持屏幕常亮', () async {
    await NativeChannels.setKeepScreenOn(true);
    await NativeChannels.setKeepScreenOn(false);

    expect(calls, hasLength(2));
    expect(calls[0].method, 'setKeepScreenOn');
    expect(calls[0].arguments, {'enabled': true});
    expect(calls[1].method, 'setKeepScreenOn');
    expect(calls[1].arguments, {'enabled': false});
  });

  test('通道缺失时静默忽略，不影响页面', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await expectLater(NativeChannels.setKeepScreenOn(true), completes);
  });
}
