import Flutter
import UIKit

/// 视频播放期间禁止系统自动息屏（`UIApplication.isIdleTimerDisabled`）。
///
/// Dart 侧在视频开始播放时置 true、暂停 / 播完 / 离开播放页 / 应用退后台时
/// 置回 false。不改系统「自动锁定」设置，只影响当前前台播放。
final class TiebaScreenAwake {
  func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "frosted/screen",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "setKeepScreenOn" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let arguments = call.arguments as? [String: Any]
      let enabled = arguments?["enabled"] as? Bool ?? false
      DispatchQueue.main.async {
        UIApplication.shared.isIdleTimerDisabled = enabled
        result(nil)
      }
    }
  }
}
