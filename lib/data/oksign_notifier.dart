import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'im_center.dart';
import 'notice_center.dart';

/// 点击系统通知后的路由载荷。
class NoticeNotificationPayload {
  const NoticeNotificationPayload({
    required this.action,
    this.noticeId = '',
    this.threadId = 0,
    this.postId = 0,
    this.forumName = '',
    this.title = '',
    this.peerUid = 0,
    this.peerPortrait = '',
  });

  final String action; // 'thread' | 'notice_center' | 'dm'
  final String noticeId;
  final int threadId;
  final int postId;
  final String forumName;
  final String title;
  final int peerUid;
  final String peerPortrait;

  bool get isThread => action == 'thread' && threadId > 0;
  bool get isPrivateMessage => action == 'dm' && peerUid > 0;

  static String encodeNoticeCenter() =>
      jsonEncode(const {'action': 'notice_center'});

  static String encodeThread(NoticeItem notice) => jsonEncode({
    'action': 'thread',
    'noticeId': notice.id,
    'threadId': notice.item.threadId,
    'postId': notice.item.postId,
    'forumName': notice.item.forumName,
    'title': notice.item.title,
  });

  static String encodePrivateMessage(ImIncomingEvent event) => jsonEncode({
    'action': 'dm',
    'peerUid': event.peerUid,
    'title': event.peerName,
    'peerPortrait': event.peerPortrait,
  });

  static NoticeNotificationPayload? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final action = decoded['action']?.toString() ?? '';
      if (action.isEmpty) return null;
      int toInt(Object? v) =>
          v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
      return NoticeNotificationPayload(
        action: action,
        noticeId: decoded['noticeId']?.toString() ?? '',
        threadId: toInt(decoded['threadId']),
        postId: toInt(decoded['postId']),
        forumName: decoded['forumName']?.toString() ?? '',
        title: decoded['title']?.toString() ?? '',
        peerUid: toInt(decoded['peerUid']),
        peerPortrait: decoded['peerPortrait']?.toString() ?? '',
      );
    } on FormatException {
      return null;
    }
  }
}

/// 统一管理全应用的本地系统通知插件实例，避免多处 initialize 互相覆盖点击回调。
class _SystemNotificationBridge {
  static const icon = 'ic_stat_oksign';

  /// Windows 通知身份：未打包 MSIX 时由插件自己写注册表注册这个 AUMID。
  static const windowsAppName = 'TiebaFrosted';
  static const windowsAppUserModelId = 'com.tiebafrosted.app';

  /// 通知点击回调的 GUID。必须是合法 GUID 字面量——格式不合法时插件 C++ 侧会崩，
  /// 所以下面 [_isValidGuid] 还兜了一层。
  static const windowsActivationGuid =
      '0F7C1B31-8D6E-4A2F-9C1E-3B5D7A9C4E21';

  final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<String> _tapController =
      StreamController<String>.broadcast();
  final List<String> _queuedPayloads = [];

  bool _initialised = false;
  bool _permissionRequested = false;
  bool _granted = true;
  bool _launchConsumed = false;

  static bool get isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android || isWindows);

  static bool _isValidGuid(String value) => RegExp(
    r'^\{?[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\}?$',
  ).hasMatch(value);

  static WindowsInitializationSettings? _windowsSettings() {
    if (!isWindows) return null;
    // 兜底：常量被改坏时退回一个确定合法的 GUID，别让它在 C++ 侧炸。
    final guid = _isValidGuid(windowsActivationGuid)
        ? windowsActivationGuid
        : '0F7C1B31-8D6E-4A2F-9C1E-3B5D7A9C4E21';
    return WindowsInitializationSettings(
      appName: windowsAppName,
      appUserModelId: windowsAppUserModelId,
      guid: guid,
    );
  }

  /// Windows 平台实现（用来更新进度条等 Windows 专属能力）。
  FlutterLocalNotificationsWindows? get windowsImplementation =>
      plugin.resolvePlatformSpecificImplementation<
        FlutterLocalNotificationsWindows
      >();

  Stream<String> get taps {
    if (_queuedPayloads.isNotEmpty) {
      final pending = List<String>.of(_queuedPayloads);
      _queuedPayloads.clear();
      scheduleMicrotask(() {
        for (final p in pending) {
          if (!_tapController.isClosed) _tapController.add(p);
        }
      });
    }
    return _tapController.stream;
  }

  Future<bool> ensureReady({bool requestPermission = false}) async {
    if (!supported) return false;
    if (!_initialised) {
      _initialised = true;
      try {
        await plugin.initialize(
          settings: InitializationSettings(
            android: const AndroidInitializationSettings(icon),
            windows: _windowsSettings(),
          ),
          onDidReceiveNotificationResponse: (response) {
            final payload = response.payload;
            if (payload == null || payload.isEmpty) return;
            if (_tapController.hasListener) {
              _tapController.add(payload);
            } else {
              _queuedPayloads.add(payload);
            }
          },
        );
      } on Object {
        _granted = false;
        return false;
      }
    }
    if (requestPermission && !_permissionRequested) {
      _permissionRequested = true;
      await this.requestPermission();
    } else if (!requestPermission && !isWindows) {
      try {
        final android = plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        _granted = await android?.areNotificationsEnabled() ?? true;
      } on Object {
        // 无活动上下文或旧版本时默认放行，交由系统过滤。
      }
    }
    return _granted;
  }

  Future<bool> requestPermission() async {
    if (!supported) return false;
    if (!_initialised) {
      await ensureReady(requestPermission: false);
    }
    // Windows 没有运行时通知权限申请：系统设置里关掉「通知」就收不到，
    // 这里没有可调用的 API，直接当作允许。
    if (isWindows) {
      _granted = true;
      return true;
    }
    try {
      final android = plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      _granted = await android?.requestNotificationsPermission() ?? true;
    } on Object {
      _granted = false;
    }
    return _granted;
  }

  Future<NoticeNotificationPayload?> consumeLaunchPayload() async {
    if (!supported || _launchConsumed) return null;
    _launchConsumed = true;
    await ensureReady(requestPermission: false);
    try {
      final details = await plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) {
        return NoticeNotificationPayload.tryParse(
          details?.notificationResponse?.payload,
        );
      }
    } on Object {
      // 忽略异常
    }
    return null;
  }
}

final _bridge = _SystemNotificationBridge();

/// 「一键签到 / 定时签到」的系统通知栏播报：低优先级渠道、固定 id 原地刷新。
///
/// Android 用同一 id 反复 show 覆盖；Windows 没有包身份（MSIX）时 `cancel` 不生效、
/// 反复 show 会让通知堆叠，所以桌面改成「第一次 show 带进度条，之后用
/// updateProgressBar 原地刷」。
///
/// 只在 Android / Windows 上真正发通知；其他平台与测试环境静默降级，调用方不必判断。
class OkSignNotifier {
  static const channelId = 'tieba_frosted_oksign';
  static const _channelName = '一键签到';
  static const _channelDescription = '一键全签与定时签到的进度与结果';
  static const _notificationId = 1089;
  static const _windowsProgressBarId = 'oksign';

  /// Windows 上是否已经发过那条签到通知（之后只更新进度条）。
  bool _windowsShown = false;

  /// 发一条或原地更新当前进度。[ongoing] 为真时通知不可滑走。
  /// [progress] 是 0–1 的完成度，桌面用它画进度条；Android 忽略。
  /// [requestPermission] 在后台无界面任务中应传 false。
  Future<void> show({
    required String title,
    required String text,
    Color? accent,
    bool ongoing = false,
    bool requestPermission = true,
    double? progress,
  }) async {
    final ok = await _bridge.ensureReady(requestPermission: requestPermission);
    if (!ok) return;
    if (_SystemNotificationBridge.isWindows) {
      await _showOnWindows(title: title, text: text, progress: progress);
      return;
    }
    try {
      await _bridge.plugin.show(
        id: _notificationId,
        title: title,
        body: text,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            _channelName,
            channelDescription: _channelDescription,
            icon: _SystemNotificationBridge.icon,
            importance: Importance.low,
            priority: Priority.low,
            color: accent,
            ongoing: ongoing,
            autoCancel: !ongoing,
            onlyAlertOnce: true,
            playSound: false,
            enableVibration: false,
            channelShowBadge: false,
            showProgress: progress != null,
            maxProgress: 100,
            progress: ((progress ?? 0) * 100).round().clamp(0, 100),
            styleInformation: BigTextStyleInformation(
              text,
              contentTitle: title,
            ),
          ),
        ),
      );
    } on Object {
      // 通知失败不该打断签到。
    }
  }

  /// Windows：一条通知 + 一条进度条，之后只更新进度条。
  ///
  /// 未打包 MSIX 时 `cancel` 不生效，所以这里不靠「删旧发新」，而是让同一条通知
  /// 自己刷新——否则一次全签会堆出十几条同名通知。
  Future<void> _showOnWindows({
    required String title,
    required String text,
    double? progress,
  }) async {
    final bar = WindowsProgressBar(
      id: _windowsProgressBarId,
      status: '$title · $text',
      value: progress,
      title: title,
    );
    try {
      if (_windowsShown) {
        final result = await _bridge.windowsImplementation?.updateProgressBar(
          notificationId: _notificationId,
          progressBar: bar,
        );
        if (result == NotificationUpdateResult.success) return;
      }
      await _bridge.plugin.show(
        id: _notificationId,
        title: title,
        body: text,
        notificationDetails: NotificationDetails(
          windows: WindowsNotificationDetails(
            progressBars: [bar],
            // 签到是后台动作，别打断用户。
            audio: WindowsNotificationAudio.silent(),
          ),
        ),
      );
      _windowsShown = true;
    } on Object {
      // 通知失败不该打断签到。
    }
  }

  Future<void> cancel() async {
    if (!_SystemNotificationBridge.supported) return;
    try {
      await _bridge.plugin.cancel(id: _notificationId);
      _windowsShown = false;
    } on Object {
      // 同上。
    }
  }
}

/// 通知中心（回复 / 点赞 / @提到）的系统通知栏播报，支持点击通知直达对应帖子或通知中心。
class NoticeSystemNotifier {
  static const channelId = 'tieba_frosted_notices';
  static const _channelName = '回复、点赞与 @提到';
  static const _channelDescription = '收到新回复、点赞或在帖子里被 @ 时的系统通知';
  static const _notificationId = 2089;

  Stream<NoticeNotificationPayload> get taps => _bridge.taps
      .map(NoticeNotificationPayload.tryParse)
      .where((p) => p != null)
      .cast<NoticeNotificationPayload>();

  Future<bool> ensureReady({bool requestPermission = false}) =>
      _bridge.ensureReady(requestPermission: requestPermission);

  Future<bool> requestPermission() => _bridge.requestPermission();

  Future<NoticeNotificationPayload?> consumeLaunchPayload() =>
      _bridge.consumeLaunchPayload();

  static String _snippetOf(NoticeItem notice) {
    final content = notice.item.content.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (content.isNotEmpty) return content;
    final title = notice.item.title.trim();
    if (title.isNotEmpty) return title;
    return notice.action;
  }

  /// 将新到达的回复 / 点赞 / @提到 发到系统通知栏；单条直达原帖，多条聚合成收件箱摘要直达通知中心。
  Future<void> showNotices(
    List<NoticeItem> fresh, {
    Color? accent,
    bool requestPermission = false,
  }) async {
    if (fresh.isEmpty) return;
    final ok = await _bridge.ensureReady(requestPermission: requestPermission);
    if (!ok) return;

    final first = fresh.first;
    final String title;
    final String body;
    final String payload;
    final StyleInformation style;

    if (fresh.length == 1) {
      title = '${first.userName} ${first.action}';
      final snippet = _snippetOf(first);
      final forum = first.item.forumName.isNotEmpty
          ? '${first.item.forumName}吧'
          : '';
      body = snippet;
      payload = NoticeNotificationPayload.encodeThread(first);
      style = BigTextStyleInformation(
        snippet,
        contentTitle: title,
        summaryText: forum.isNotEmpty ? forum : null,
      );
    } else {
      title = '收到 ${fresh.length} 条新通知';
      body = '${first.userName}：${_snippetOf(first)}';
      payload = NoticeNotificationPayload.encodeNoticeCenter();
      style = InboxStyleInformation(
        [
          for (final item in fresh.take(5))
            '${item.userName} (${item.kind.label})：${_snippetOf(item)}',
        ],
        contentTitle: title,
        summaryText: '点击打开通知中心',
      );
    }

    try {
      await _bridge.plugin.show(
        id: _notificationId,
        title: title,
        body: body,
        payload: payload,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            _channelName,
            channelDescription: _channelDescription,
            icon: _SystemNotificationBridge.icon,
            importance: Importance.high,
            priority: Priority.high,
            color: accent,
            autoCancel: true,
            channelShowBadge: true,
            number: fresh.length,
            styleInformation: style,
          ),
          windows: WindowsNotificationDetails(
            subtitle: fresh.length == 1 && first.item.forumName.isNotEmpty
                ? '${first.item.forumName}吧'
                : null,
          ),
        ),
      );
    } on Object {
      // 通知发送失败不影响通知中心本地状态。
    }
  }

  static const dmChannelId = 'tieba_frosted_dm';
  static const _dmChannelName = '私信';
  static const _dmChannelDescription = '收到新私信时的系统通知';
  static const _dmNotificationId = 2090;

  /// 将后台补拉到的新私信推到系统通知栏，点击直达对应本地会话页。
  Future<void> showPrivateMessages(
    List<ImIncomingEvent> fresh, {
    Color? accent,
    bool requestPermission = false,
  }) async {
    if (fresh.isEmpty) return;
    final ok = await _bridge.ensureReady(requestPermission: requestPermission);
    if (!ok) return;

    final first = fresh.first;
    final String title;
    final String body;
    final String payload = NoticeNotificationPayload.encodePrivateMessage(first);
    final StyleInformation style;

    if (fresh.length == 1) {
      title = '${first.peerName} 发来私信';
      body = first.preview;
      style = BigTextStyleInformation(body, contentTitle: title);
    } else {
      title = '收到 ${fresh.length} 条新私信';
      body = '${first.peerName}：${first.preview}';
      style = InboxStyleInformation(
        [
          for (final item in fresh.take(5))
            '${item.peerName}：${item.preview}',
        ],
        contentTitle: title,
        summaryText: '点击查看本地私信',
      );
    }

    try {
      await _bridge.plugin.show(
        id: _dmNotificationId,
        title: title,
        body: body,
        payload: payload,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            dmChannelId,
            _dmChannelName,
            channelDescription: _dmChannelDescription,
            icon: _SystemNotificationBridge.icon,
            importance: Importance.high,
            priority: Priority.high,
            color: accent,
            autoCancel: true,
            channelShowBadge: true,
            number: fresh.length,
            styleInformation: style,
          ),
          windows: const WindowsNotificationDetails(),
        ),
      );
    } on Object {
      // 忽略系统通知失败
    }
  }

  Future<void> cancel() async {
    if (!_SystemNotificationBridge.supported) return;
    try {
      await _bridge.plugin.cancel(id: _notificationId);
      await _bridge.plugin.cancel(id: _dmNotificationId);
    } on Object {
      // 忽略
    }
  }
}

/// 全应用共用实例，统一插件初始化与点击分发。
final okSignNotifier = OkSignNotifier();
final noticeNotifier = NoticeSystemNotifier();
