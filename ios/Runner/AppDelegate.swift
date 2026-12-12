import Flutter
import UIKit
import WidgetKit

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
    registerHomeScreenChannel(messenger: engineBridge.applicationRegistrar.messenger())
  }

  /// Same channel and method names as `DoorSignHomeScreen` in Dart.
  private func registerHomeScreenChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "door_sign/home_screen", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "status":
        WidgetCenter.shared.getCurrentConfigurations { configurations in
          // Same as `DoorSignWidget.kind` in the widget extension.
          let pinned = (try? configurations.get())?.contains { $0.kind == "DoorSignWidget" } ?? false
          // iOS has no API to add a widget for the user.
          DispatchQueue.main.async { result(["pinned": pinned, "canRequestPin": false]) }
        }
      case "requestPin":
        result(false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
