import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Morning reminder (ADR 0014): FlutterAppDelegate forwards notification
    // taps and foreground presentation to flutter_local_notifications.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Background removal for wardrobe photos (SubjectCutout.swift, ADR 0015).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SubjectCutout") {
      SubjectCutout.attach(registrar.messenger())
    }
  }
}
