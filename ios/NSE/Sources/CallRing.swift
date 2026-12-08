import Foundation

/// A MatrixRTC ring (MSC4075) that still rings for the receiver, read from the raw event.
/// Mirrors `CallRingTracker` of the app (DECISION.md D21).
struct CallRing: Equatable {
    static let defaultLifetime: TimeInterval = 60
    static let maxLifetime: TimeInterval = 120

    /// The ring event types, with the content key that says `ring`.
    private static let ringKeys = [
        "org.matrix.msc4075.rtc.notification": "notification_type",
        "org.matrix.msc4075.call.notify": "notify_type"
    ]

    let isVideo: Bool
    let expiresAt: Date

    static func isRingType(_ type: String?) -> Bool {
        type.map { ringKeys[$0] != nil } ?? false
    }

    /// nil when the event does not ring the receiver: not a ring, their own, lapsed, or naming other people only.
    init?(event: [String: Any], receiverID: String, now: Date = Date()) {
        guard let type = event["type"] as? String,
              let key = Self.ringKeys[type],
              let content = event["content"] as? [String: Any],
              content[key] as? String == "ring",
              let sender = event["sender"] as? String, sender != receiverID,
              let sentAt = event["origin_server_ts"] as? Int,
              !Self.mentionsOnlyOthers(content, receiverID: receiverID) else {
            return nil
        }
        // From the server time, not `sender_ts`: the clock of the caller cannot make a ring last.
        let lifetime = (content["lifetime"] as? Int).map { min(TimeInterval($0) / 1000, Self.maxLifetime) } ?? Self.defaultLifetime
        let expiresAt = Date(timeIntervalSince1970: TimeInterval(sentAt) / 1000 + lifetime)
        guard expiresAt > now else { return nil }
        self.expiresAt = expiresAt
        isVideo = content["m.call.intent"] as? String == "video"
    }

    /// For a ring read by the SDK, which gives its expiry (ms) but not its lifetime.
    static func isRinging(sentAt: UInt64, expirationTs: UInt64, now: Date = Date()) -> Bool {
        let expiresAt = min(expirationTs, sentAt + UInt64(maxLifetime * 1000))
        return Date(timeIntervalSince1970: TimeInterval(expiresAt) / 1000) > now
    }

    private static func mentionsOnlyOthers(_ content: [String: Any], receiverID: String) -> Bool {
        guard let mentions = content["m.mentions"] as? [String: Any], mentions["room"] as? Bool != true,
              let userIDs = mentions["user_ids"] as? [String], !userIDs.isEmpty else {
            return false
        }
        return !userIDs.contains(receiverID)
    }
}
