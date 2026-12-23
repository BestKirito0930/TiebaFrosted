import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    TiebaWebSession().register(with: engineBridge.applicationRegistrar.messenger())
    TiebaNativeHttp().register(with: engineBridge.applicationRegistrar.messenger())
    TiebaScreenAwake().register(with: engineBridge.applicationRegistrar.messenger())
  }
}
