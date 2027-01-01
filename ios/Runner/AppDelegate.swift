import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var trafficChannel: FlutterMethodChannel?
  private let trafficPresentation = TrafficNotificationPresentation()
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "TrafficLeaveAlerts") else { return }
    UNUserNotificationCenter.current().delegate = trafficPresentation
    let channel = FlutterMethodChannel(
      name: "sajilyatra/traffic_leave", binaryMessenger: registrar.messenger())
    trafficChannel = channel
    channel.setMethodCallHandler { call, result in
      let center = UNUserNotificationCenter.current()
      let defaults = UserDefaults.standard
      let key = "traffic_leave_plan"
      let identifier = "traffic_leave_alert"
      switch call.method {
      case "permission":
        center.requestAuthorization(options: [.alert, .sound, .badge]) { allowed, _ in
          DispatchQueue.main.async { result(allowed) }
        }
      case "get":
        let raw = defaults.string(forKey: key)
        if let raw = raw, let data = raw.data(using: .utf8),
           let plan = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let leave = plan["leaveMs"] as? NSNumber,
           leave.doubleValue / 1000 > Date().timeIntervalSince1970 - 60 {
          result(raw)
        } else {
          defaults.removeObject(forKey: key)
          result(nil)
        }
      case "schedule":
        guard let raw = call.arguments as? String, let data = raw.data(using: .utf8),
              let plan = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let title = plan["title"] as? String, let body = plan["body"] as? String,
              let leave = plan["leaveMs"] as? NSNumber,
              let arrival = plan["arrivalMs"] as? NSNumber,
              arrival.doubleValue / 1000 > Date().timeIntervalSince1970 else {
          result(FlutterError(code: "invalid_plan", message: "Invalid trip", details: nil))
          return
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let delay = max(1, leave.doubleValue / 1000 - Date().timeIntervalSince1970)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        center.add(request) { error in
          DispatchQueue.main.async {
            if error != nil {
              result(FlutterError(code: "schedule_failed", message: "Could not schedule alert", details: nil))
            } else {
              defaults.set(raw, forKey: key)
              result(nil)
            }
          }
        }
      case "cancel":
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        defaults.removeObject(forKey: key)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

private class TrafficNotificationPresentation: NSObject, UNUserNotificationCenterDelegate {
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if #available(iOS 14.0, *) {
      completionHandler([.banner, .sound])
    } else {
      completionHandler([.alert, .sound])
    }
  }
}
