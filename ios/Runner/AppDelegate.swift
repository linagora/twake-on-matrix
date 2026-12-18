import UIKit
import Flutter
import Intents
import receive_sharing_intent

let apnTokenKey = "apnToken"
let shareTargetIdsKey = "twakeShareTargetIds"
let sharesToSkipKey = "twakeSharesToSkip"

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
        deleteLegacyShareSuggestionsOnce()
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
                    result(Self.takeShareTargetId())
                case "clear":
                    INInteraction.deleteAll { error in
                        DispatchQueue.main.async { result(Self.flutterResult(of: error)) }
                    }
                case "remove":
                    let group = DispatchGroup()
                    var failure: Error?
                    for id in call.arguments as? [String] ?? [] {
                        group.enter()
                        INInteraction.delete(with: id) { error in
                            DispatchQueue.main.async {
                                if let error { failure = error }
                                group.leave()
                            }
                        }
                    }
                    group.notify(queue: .main) { result(Self.flutterResult(of: failure)) }
                case "publish":
                    result(nil)
                default:
                    result(FlutterMethodNotImplemented)
                }
            }
    }

    private static func takeShareTargetId() -> String? {
        let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupId") as? String
        guard let defaults = group.flatMap({ UserDefaults(suiteName: $0) }) else { return nil }
        let pending = defaults.stringArray(forKey: shareTargetIdsKey) ?? []
        let appended = (defaults.stringArray(forKey: shareTargetIdsKey) ?? []).dropFirst(pending.count)
        defaults.set(Array(appended), forKey: shareTargetIdsKey)
        let toSkip = defaults.integer(forKey: sharesToSkipKey)
        if toSkip > 0 {
            defaults.set(toSkip - 1, forKey: sharesToSkipKey)
            return nil
        }
        if pending.count > 1 { defaults.set(pending.count - 1, forKey: sharesToSkipKey) }
        guard pending.count == 1, let id = pending.first, !id.isEmpty else { return nil }
        return id
    }

    private static func flutterResult(of error: Error?) -> Any? {
        guard let error else { return nil }
        return FlutterError(code: "share_suggestions", message: error.localizedDescription, details: nil)
    }

    private func deleteLegacyShareSuggestionsOnce() {
        let key = "legacyShareSuggestionsDeleted"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        INInteraction.deleteAll { error in
            if error == nil { UserDefaults.standard.set(true, forKey: key) }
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
