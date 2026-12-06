// Windows 系统通知的运行时探针。
//
// widget 测试跑不到真通知（要真引擎 + 真 WinRT），所以留一个可执行的探针：
// ① 初始化 `WindowsInitializationSettings`（含 AUMID / 激活 GUID）；
// ② 发一条带进度条的通知，再原地更新一次进度；
// ③ 打印每一步的结果，供人工核对事件与注册表。
//
// 用法：
//   flutter run -d windows -t tool/notify_probe.dart
// 验完可以顺手看一眼注册表是否注册了 AUMID：
//   Get-ItemProperty 'HKCU:\Software\Classes\AppUserModelId\com.tiebafrosted.app'
//
// 注意：未打包成 MSIX 时没有「包身份」，cancel / getActiveNotifications 不生效，
// 这是插件文档写明的限制，探针里单独标出来。

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

const String _aumid = 'com.tiebafrosted.app';
const String _guid = '0F7C1B31-8D6E-4A2F-9C1E-3B5D7A9C4E21';
const int _probeId = 99001;
const String _barId = 'notify-probe';

void _log(String message) => stdout.writeln('[NOTIFY-PROBE] $message');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 需要一个真正的 Flutter 视图（通知的激活回调走插件通道）。
  runApp(const Directionality(
    textDirection: TextDirection.ltr,
    child: _ProbeView(),
  ));
}

class _ProbeView extends StatefulWidget {
  const _ProbeView();

  @override
  State<_ProbeView> createState() => _ProbeViewState();
}

class _ProbeViewState extends State<_ProbeView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  Future<void> _run() async {
    final plugin = FlutterLocalNotificationsPlugin();
    bool? ok;
    try {
      ok = await plugin.initialize(
        settings: const InitializationSettings(
          windows: WindowsInitializationSettings(
            appName: 'TiebaFrosted',
            appUserModelId: _aumid,
            guid: _guid,
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          _log('tap payload: ${response.payload}');
        },
      );
    } on Object catch (e) {
      _log('initialize EXCEPTION: $e');
      _log('RESULT: FAIL(initialize)');
      exit(1);
    }
    _log('initialize: $ok');

    final impl = plugin
        .resolvePlatformSpecificImplementation<FlutterLocalNotificationsWindows>();
    _log('platform impl: ${impl.runtimeType}');

    try {
      // 带进度条的通知：后面要在同一条上原地更新。
      await plugin.show(
        id: _probeId,
        title: 'TiebaFrosted 通知探针',
        body: '看到这条说明 Windows 通知链路通了',
        notificationDetails: NotificationDetails(
          windows: WindowsNotificationDetails(
            progressBars: [
              WindowsProgressBar(
                id: _barId,
                status: '准备中',
                value: 0.3,
                title: '签到进度',
              ),
            ],
            audio: WindowsNotificationAudio.silent(),
          ),
        ),
      );
      _log('show: ok（体感应为一条带 30% 进度条的静音通知）');
    } on Object catch (e) {
      _log('show EXCEPTION: $e');
      _log('RESULT: FAIL(show)');
      exit(1);
    }

    await Future<void>.delayed(const Duration(seconds: 2));

    try {
      final result = await impl?.updateProgressBar(
        notificationId: _probeId,
        progressBar: WindowsProgressBar(
          id: _barId,
          status: '更新到 80%',
          value: 0.8,
          title: '签到进度',
        ),
      );
      _log('updateProgressBar: $result');
    } on Object catch (e) {
      _log('updateProgressBar EXCEPTION: $e');
    }

    try {
      // 没有包身份时这里会返回空数组（插件文档写明的限制）。
      final active = await plugin.getActiveNotifications();
      _log('getActiveNotifications: ${active.length} 条（无 MSIX 包身份时应为 0）');
    } on Object catch (e) {
      _log('getActiveNotifications EXCEPTION: $e');
    }

    _log('RESULT: PASS（通知已发；请人工确认右下角是否出现「TiebaFrosted 通知探针」）');
    await Future<void>.delayed(const Duration(seconds: 2));
    exit(0);
  }

  @override
  Widget build(BuildContext context) => const ColoredBox(color: Color(0xFF202124));
}
