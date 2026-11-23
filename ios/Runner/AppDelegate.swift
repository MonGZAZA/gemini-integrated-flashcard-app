import UIKit
import Flutter
import UserNotifications
import flutter_local_notifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {

    print("[AppDelegate] didFinishLaunchingWithOptions START")

    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
      print("[AppDelegate] UNUserNotificationCenter delegate set to self")
    }

    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      print("[AppDelegate] PluginRegistrantCallback called")
      GeneratedPluginRegistrant.register(with: registry)
    }

    GeneratedPluginRegistrant.register(with: self)
    print("[AppDelegate] GeneratedPluginRegistrant.register DONE")

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
