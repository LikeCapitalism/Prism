import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PrismAppIcon") else { return }
    let channel = FlutterMethodChannel(name: "prism/app_icon", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "set" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let args = call.arguments as? [String: Any]
      let name = (args?["name"] as? String).map { "AppIcon-\($0)" }
      let app = UIApplication.shared
      guard app.supportsAlternateIcons, app.alternateIconName != name else {
        result(nil)
        return
      }
      app.setAlternateIconName(name) { error in
        result(error.map { FlutterError(code: "icon", message: $0.localizedDescription, details: nil) })
      }
    }
  }
}
