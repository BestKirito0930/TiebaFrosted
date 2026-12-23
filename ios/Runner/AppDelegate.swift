
import Flutter
import UIKit
import Photos

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
  }

  func didInitializeImplicitFlutterEngine(
    _ engineBridge: FlutterImplicitEngineBridge
  ) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()

    // 保留当前版本已有的原生功能
    TiebaWebSession().register(with: messenger)
    TiebaNativeHttp().register(with: messenger)
    TiebaScreenAwake().register(with: messenger)

    // 系统浏览器
    let browserChannel = FlutterMethodChannel(
      name: "frosted/browser",
      binaryMessenger: messenger
    )

    browserChannel.setMethodCallHandler { call, result in
      guard call.method == "open" else {
        result(FlutterMethodNotImplemented)
        return
      }

      guard
        let args = call.arguments as? [String: Any],
        let urlString = args["url"] as? String,
        let url = URL(string: urlString),
        let scheme = url.scheme?.lowercased(),
        scheme == "http" || scheme == "https",
        url.host != nil
      else {
        result(false)
        return
      }

      DispatchQueue.main.async {
        UIApplication.shared.open(url, options: [:]) { success in
          result(success)
        }
      }
    }

    // 保存图片到系统相册
    let mediaChannel = FlutterMethodChannel(
      name: "frosted/media",
      binaryMessenger: messenger
    )

    mediaChannel.setMethodCallHandler { call, result in
      guard call.method == "saveImage" else {
        result(FlutterMethodNotImplemented)
        return
      }

      guard
        let args = call.arguments as? [String: Any],
        let typedData = args["bytes"] as? FlutterStandardTypedData,
        let image = UIImage(data: typedData.data)
      else {
        result(
          FlutterError(
            code: "save_failed",
            message: "图片数据无效",
            details: nil
          )
        )
        return
      }

      PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
        guard status == .authorized else {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "permission_denied",
                message: "没有添加照片到相册的权限",
                details: nil
              )
            )
          }
          return
        }

        var assetIdentifier: String?

        PHPhotoLibrary.shared().performChanges({
          let request = PHAssetChangeRequest.creationRequestForAsset(
            from: image
          )
          assetIdentifier = request.placeholderForCreatedAsset?.localIdentifier
        }) { success, error in
          DispatchQueue.main.async {
            if success, let identifier = assetIdentifier {
              result(identifier)
            } else {
              result(
                FlutterError(
                  code: "save_failed",
                  message: error?.localizedDescription ?? "保存图片失败",
                  details: nil
                )
              )
            }
          }
        }
      }
    }
  }
}
