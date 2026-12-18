//
// Copyright 2023 New Vector Ltd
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

import Foundation
import MatrixRustSDK

final class NSEUserSession {
    private let baseClient: Client
    private let notificationClient: NotificationClient
    private let userID: String
    private let delegateHandle: TaskHandle?
    private(set) lazy var mediaProvider: MediaProviderProtocol = MediaProvider(mediaLoader: MediaLoader(client: baseClient),
                                                                               imageCache: .onlyOnDisk,
                                                                               backgroundTaskService: nil)

    init(credentials: KeychainCredentials,
         roomID: String,
         clientSessionDelegate: ClientSessionDelegate,
         recoveryKey: String?) async throws {
        userID = credentials.userID
        baseClient = try await ClientBuilder()
            .sessionPaths(dataPath: URL.sessionsBaseDirectory(userId: userID, deviceId: credentials.restorationToken.session.deviceId).path,
                          cachePath: URL.cacheBaseDirectory(userId: userID, deviceId: credentials.restorationToken.session.deviceId).path)
            // The session already knows its homeserver: no well-known lookup
            // on the server name, which some deployments do not serve.
            .homeserverUrl(url: credentials.restorationToken.session.homeserverUrl)
            .userAgent(userAgent: UserAgentBuilder.makeASCIIUserAgent())
            .backupDownloadStrategy(backupDownloadStrategy: .afterDecryptionFailure)
            .crossProcessLockConfig(crossProcessLockConfig: .multiProcess(holderName: InfoPlistReader.main.bundleIdentifier))
            .setSessionDelegate(sessionDelegate: clientSessionDelegate)
            .build()
        
        delegateHandle = try baseClient.setDelegate(delegate: ClientDelegateWrapper())
        try await baseClient.restoreSessionWith(session: credentials.restorationToken.session,
                                                roomLoadSettings: .one(roomId: roomID))
        
        if let recoveryKey {
            do {
                MXLog.info("NSE: Registering backup recovery key...")
                try await baseClient.encryption().recover(recoveryKey: recoveryKey)
                MXLog.info("NSE: Backup recovery key registered successfully")
            } catch {
                MXLog.warning("NSE: Failed to register backup recovery key (will attempt decryption without it): \(error)")
            }
        } else {
            MXLog.info("NSE: No backup recovery key found in keychain, skipping recovery")
        }

        notificationClient = try await baseClient
            .notificationClient(processSetup: .multipleProcesses)
    }
    
    /// This device's identity key: the app cross-signs the device only if the
    /// server publishes this key for it.
    func ed25519Key() async -> String? {
        await baseClient.encryption().ed25519Key()
    }

    func callStillRings(_ ring: CallRing, roomID: String, ringID: String) async -> Bool {
        guard let session = try? baseClient.session() else { return true }
        let credentials = HTTPCredentials(accessToken: session.accessToken,
                                          userId: session.userId,
                                          homeserverUrl: session.homeserverUrl,
                                          pusherNotificationClientIdentifier: "")
        return await NSEHTTPSession(credentials: credentials).callStillRings(ring, roomID: roomID, ringID: ringID)
    }

    // Retry delays in milliseconds; kept as ms for readability, converted to ns at call site.
    private static let retryDelaysMs: [UInt64] = [300, 800]

    func notificationItemProxy(roomID: String, eventID: String) async -> NotificationItemProxyProtocol? {
        var proxy = await fetchNotificationItem(roomID: roomID, eventID: eventID)
        guard proxy?.isEncrypted == true else { return proxy }

        // Recovery key is registered in init, but decryption may not have settled yet.
        // Two bounded retries give the Rust SDK time to decrypt without blocking indefinitely.
        for (attempt, delayMs) in Self.retryDelaysMs.enumerated() {
            MXLog.info("NSE: Notification still encrypted, retrying after \(delayMs)ms (attempt \(attempt + 1)) - roomID: \(roomID)")
            try? await Task.sleep(nanoseconds: delayMs * 1_000_000)
            // Only overwrite proxy when the retry returns a value, to avoid losing
            // the encrypted fallback if the SDK transiently returns nil.
            if let retried = await fetchNotificationItem(roomID: roomID, eventID: eventID) {
                proxy = retried
            }
            if proxy?.isEncrypted != true { break }
        }

        if proxy?.isEncrypted == true {
            MXLog.warning("NSE: Notification remains encrypted after \(Self.retryDelaysMs.count) retries - roomID: \(roomID)")
        }

        return proxy
    }

    private func fetchNotificationItem(roomID: String, eventID: String) async -> NotificationItemProxyProtocol? {
        do {
            let status = try await notificationClient.getNotification(roomId: roomID, eventId: eventID)
            switch status {
            case .event(let notification):
                return NotificationItemProxy(notificationItem: notification,
                                             eventID: eventID,
                                             receiverID: userID,
                                             roomID: roomID)
            case .eventFilteredOut:
                MXLog.info("NSE: Notification event filtered out - roomID: \(roomID) eventID: \(eventID)")
                return nil
            case .eventNotFound:
                MXLog.info("NSE: Notification event not found - roomID: \(roomID) eventID: \(eventID)")
                return nil
            case .eventRedacted:
                MXLog.info("NSE: Notification event redacted - roomID: \(roomID) eventID: \(eventID)")
                return nil
            }
        } catch {
            MXLog.error("NSE: Could not get notification's content, error: \(error)")
            return nil
        }
    }
}

private class ClientDelegateWrapper: ClientDelegate {
    // MARK: - ClientDelegate

    func didReceiveAuthError(isSoftLogout: Bool) {
        MXLog.error("Received authentication error, the NSE can't handle this.")
    }

    func onBackgroundTaskErrorReport(taskName: String, error: BackgroundTaskFailureReason) {
        MXLog.error("NSE: Background task \(taskName) failed: \(error)")
    }
}
