import UIKit
import Flutter
import Intents
import receive_sharing_intent

let apnTokenKey = "apnToken"
let shareTargetIdKey = "twakeShareTargetId"

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  var twakeApnChannel: FlutterMethodChannel?
  var initialNotiInfo: Any?
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    initialNotiInfo = launchOptions?[.remoteNotification]
    
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
    
    
    func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
        GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
        twakeApnChannel = createApnChannel(engineBridge.applicationRegistrar.messenger())
        createShareTargetsChannel(engineBridge.applicationRegistrar.messenger())
        // Registering the plugins hands the notification center to fcm_shared_isolate:
        // take it back so taps and foreground pushes reach this delegate again.
        UNUserNotificationCenter.current().delegate = self
    }
    
    func createApnChannel(_ messenger: FlutterBinaryMessenger) -> FlutterMethodChannel {
        let twakeApnChannel = FlutterMethodChannel(
            name: "twake_apn",
            binaryMessenger: messenger)
        twakeApnChannel.setMethodCallHandler { [weak self ] call, result in
            switch call.method {
            case "getToken":
                result(UserDefaults.standard.string(forKey: apnTokenKey))
            case "getInitialNoti":
                result(self?.initialNotiInfo)
                self?.initialNotiInfo = nil
            case "clearAll":
                UIApplication.shared.applicationIconBadgeNumber = 0
                let center = UNUserNotificationCenter.current()
                center.removeAllDeliveredNotifications()
                center.removeAllPendingNotificationRequests()
                result(true)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
        return twakeApnChannel
    }
    
    // The chat picked in the share sheet, written by the share extension.
    // Nothing to publish: iOS suggests the chats of the message intents the
    // notification extension donates; `clear` and `remove` delete them.
    func createShareTargetsChannel(_ messenger: FlutterBinaryMessenger) {
        FlutterMethodChannel(name: "twake.chat/share_targets", binaryMessenger: messenger)
            .setMethodCallHandler { call, result in
                switch call.method {
                case "takeShareTargetId":
                    let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupId") as? String
                    let defaults = group.flatMap { UserDefaults(suiteName: $0) }
                    result(defaults?.string(forKey: shareTargetIdKey))
                    defaults?.removeObject(forKey: shareTargetIdKey)
                case "clear":
                    // The donations of the notification extension are the share
                    // suggestions: they leave with the account.
                    INInteraction.deleteAll { _ in DispatchQueue.main.async { result(nil) } }
                case "remove":
                    // The rooms the user left: the notification extension
                    // groups its donations by these ids.
                    for id in call.arguments as? [String] ?? [] {
                        INInteraction.delete(with: id) { error in
                            if let error { NSLog("Unable to delete a share suggestion: \(error)") }
                        }
                    }
                    result(nil)
                case "publish":
                    result(nil)
                default:
                    result(FlutterMethodNotImplemented)
                }
            }
    }

    override func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.base64EncodedString()
        // Save the token to use in the future
        UserDefaults.standard.set(token, forKey: apnTokenKey)
    }

    override func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
        let sharingIntent = SwiftReceiveSharingIntentPlugin.instance
        if sharingIntent.hasMatchingSchemePrefix(url: url) {
            return sharingIntent.application(app, open: url, options: options)
        }

        return super.application(app, open: url, options:options)
    }
    
    override func userNotificationCenter(_ center: UNUserNotificationCenter,
                                         willPresent notification: UNNotification,
                                         withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let userInfo = notification.request.content.userInfo
        twakeApnChannel?.invokeMethod("willPresent", arguments: userInfo)
        let isRemoteNotification = userInfo["event_id"] != nil
        // Hide remote noti when in foreground, decrypted noti will show by dart
        completionHandler(isRemoteNotification ? [] : [.alert, .badge, .sound])
    }

    override func userNotificationCenter(_ center: UNUserNotificationCenter,
                                         didReceive response: UNNotificationResponse,
                                         withCompletionHandler completionHandler: @escaping () -> Void) {
        let userInfo = response.notification.request.content.userInfo
        twakeApnChannel?.invokeMethod("didReceive", arguments: userInfo)
        completionHandler()
    }
}
