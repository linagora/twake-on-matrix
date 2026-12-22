//
// Copyright 2022 New Vector Ltd
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

import Intents
import MatrixRustSDK
import UserNotifications

class NotificationServiceExtension: UNNotificationServiceExtension {
    private let settings = NSESettings()
    private let notificationContentBuilder = NotificationContentBuilder(messageEventStringBuilder: RoomMessageEventStringBuilder(attributedStringBuilder: AttributedStringBuilder(permalinkBaseURL: .homeDirectory)))
    private lazy var keychainController = KeychainController(service: .sessions,
                                                             accessGroup: InfoPlistReader.main.keychainAccessGroupIdentifier)
    private var handler: ((UNNotificationContent) -> Void)?
    private var modifiedContent: UNMutableNotificationContent?
    private var userSession: NSEUserSession?

    override func didReceive(_ request: UNNotificationRequest,
                             withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        guard !DataProtectionManager.isDeviceLockedAfterReboot(containerURL: URL.appGroupContainerDirectory),
              let roomId = request.roomId,
              let eventId = request.eventId,
              let clientID = request.pusherNotificationClientIdentifier else {
            return contentHandler(request.content)
        }

        let credentials = keychainController.restorationTokens().first(where: { $0.restorationToken.dedicated == true && $0.restorationToken.pusherNotificationClientIdentifier == clientID })
        let httpCredentials = keychainController.httpCredentials(forClientID: clientID)
        guard credentials != nil || httpCredentials != nil else {
            // We cannot process this notification, it might be due to one of these:
            // - Device rebooted and locked
            // - Not a Matrix notification
            // - User is not signed in
            // - NotificationID could not be resolved
            return contentHandler(request.content)
        }

        handler = contentHandler
        modifiedContent = request.content.mutableCopy() as? UNMutableNotificationContent

        NSELogger.configure()

        NSELogger.logMemory(with: tag)

        MXLog.info("\(tag) #########################################")
        MXLog.info("\(tag) Payload came: \(request.content.userInfo)")

        Task {
            // HTTP first: it needs no crypto, and an encrypted event always reads as encrypted.
            if let httpCredentials,
               await runHTTP(with: httpCredentials,
                             roomId: roomId,
                             eventId: eventId,
                             unreadCount: request.unreadCount) {
                return
            }
            if let credentials,
               await run(with: credentials,
                         roomId: roomId,
                         eventId: eventId,
                         unreadCount: request.unreadCount) {
                return
            }
            discard()
        }
    }
    
    override func serviceExtensionTimeWillExpire() {
        // Called just before the extension will be terminated by the system.
        // Use this as an opportunity to deliver your "best attempt" at modified content, otherwise the original push payload will be used.
        MXLog.warning("\(tag) serviceExtensionTimeWillExpire")
        notify()
    }

    private func run(with credentials: KeychainCredentials,
                     roomId: String,
                     eventId: String,
                     unreadCount: Int?) async -> Bool {
        MXLog.info("\(tag) run with roomId: \(roomId), eventId: \(eventId)")

        do {
            let recoveryKey = keychainController.recoveryKey(forUsername: credentials.userID)
            let userSession = try await NSEUserSession(credentials: credentials, roomID: roomId, clientSessionDelegate: keychainController, recoveryKey: recoveryKey)
            self.userSession = userSession
            if let ed25519Key = await userSession.ed25519Key() {
                keychainController.setDeviceKey(ed25519Key, forDeviceId: credentials.restorationToken.session.deviceId)
            }
            
            guard let itemProxy = await userSession.notificationItemProxy(roomID: roomId, eventID: eventId) else {
                MXLog.info("\(tag) no notification for the event")
                return false
            }

            if let ringEvent = itemProxy.callRingEvent {
                guard let ring = CallRing(event: ringEvent, receiverID: credentials.userID),
                      await userSession.callStillRings(ring, roomID: roomId, ringID: eventId) else {
                    MXLog.info("\(tag) ring no longer rings")
                    hide()
                    return true
                }
            }
            if let startEvent = itemProxy.callStartEvent, !CallRing.isCallStart(startEvent, for: credentials.userID) {
                MXLog.info("\(tag) call start for other people only")
                hide()
                return true
            }

            // After the first processing, update the modified content
            modifiedContent = try await notificationContentBuilder.content(for: itemProxy, mediaProvider: nil)
            
            guard itemProxy.hasMedia else {
                MXLog.info("\(tag) no media needed")

                // We've processed the item and no media operations needed, so no need to go further
                notify()
                return true
            }

            MXLog.info("\(tag) process with media")

            // There is some media to load, process it again
            if let latestContent = try? await notificationContentBuilder.content(for: itemProxy, mediaProvider: userSession.mediaProvider) {
                // Processing finished, hopefully with some media
                modifiedContent = latestContent
            }
            // We still notify, but without the media attachment if it fails to load
            
            // Finally update the app badge
            if let unreadCount {
                modifiedContent?.badge = NSNumber(value: unreadCount)
            }
            
            notify()
            return true
        } catch {
            MXLog.error("NSE run error: \(error)")
            return false
        }
    }

    /// Returns false when the event could not be fetched, so that the caller can try another way.
    private func runHTTP(with credentials: HTTPCredentials,
                         roomId: String,
                         eventId: String,
                         unreadCount: Int?) async -> Bool {
        MXLog.info("\(tag) runHTTP start")

        let session = NSEHTTPSession(credentials: credentials)
        let item: HTTPNotificationItem
        switch await session.notification(roomID: roomId, eventID: eventId) {
        case .item(let found):
            item = found
        case .hidden:
            MXLog.info("\(tag) call hidden: ring over or call start for others")
            hide()
            return true
        case nil:
            MXLog.info("\(tag) no HTTP notification for the event")
            return false
        }

        do {
            // Keep the text before loading the avatar, so that an expiration still delivers the preview.
            modifiedContent = try await notificationContentBuilder.content(for: item, mediaProvider: nil)
            modifiedContent?.badge = unreadCount.map { NSNumber(value: $0) }

            if item.hasMedia,
               let latestContent = try? await notificationContentBuilder.content(for: item, mediaProvider: session) {
                modifiedContent = latestContent
                modifiedContent?.badge = unreadCount.map { NSNumber(value: $0) }
            }
            notify()
            return true
        } catch {
            MXLog.error("NSE runHTTP error: \(error)")
            return false
        }
    }
    
    private func notify() {
        MXLog.info("\(tag) notify")

        guard let modifiedContent else {
            MXLog.info("\(tag) notify: no modified content")
            return discard()
        }

        handler?(modifiedContent)
        cleanUp()
    }

    /// Without the notification filtering entitlement iOS shows a push anyway: keep the default one, silent.
    private func hide() {
        let content = modifiedContent ?? UNMutableNotificationContent()
        content.sound = nil
        handler?(content)
        cleanUp()
    }

    private func discard() {
        MXLog.info("\(tag) discard")

        handler?(modifiedContent ?? UNMutableNotificationContent())
        cleanUp()
    }

    private var tag: String {
        "[NSE][\(Unmanaged.passUnretained(self).toOpaque())][\(Unmanaged.passUnretained(Thread.current).toOpaque())]"
    }

    private func cleanUp() {
        handler = nil
        modifiedContent = nil
    }

    deinit {
        cleanUp()
        NSELogger.logMemory(with: tag)
        MXLog.info("\(tag) deinit")
    }
}
