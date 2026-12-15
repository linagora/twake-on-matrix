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

    let callerID: String
    /// The membership of the caller the ring relates to.
    let callerMembershipID: String?
    let isVideo: Bool
    let expiresAt: Date

    /// The value of the content key that starts a call without ringing.
    private static let callStartValues = [
        "org.matrix.msc4075.rtc.notification": "notification",
        "org.matrix.msc4075.call.notify": "notify"
    ]

    static func isRingType(_ type: String?) -> Bool {
        type.map { ringKeys[$0] != nil } ?? false
    }

    /// A call started without ringing: shown as a message, never as a ring.
    static func isCallStart(_ event: [String: Any]) -> Bool {
        guard let type = event["type"] as? String,
              let key = ringKeys[type],
              let content = event["content"] as? [String: Any] else { return false }
        return content[key] as? String == callStartValues[type]
    }

    /// A call start the receiver is meant to see: not one naming other people only.
    static func isCallStart(_ event: [String: Any], for receiverID: String) -> Bool {
        guard isCallStart(event), let content = event["content"] as? [String: Any] else { return false }
        return !mentionsOnlyOthers(content, receiverID: receiverID)
    }

    /// A mention sounds whatever the room rule says; a room rule without a sound tweak silences;
    /// without a room rule the call-start push rule plays the default sound.
    static func callStartIsNoisy(mentioned: Bool, roomRuleSound: Bool?) -> Bool {
        mentioned || roomRuleSound ?? true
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
        callerID = sender
        callerMembershipID = (content["m.relates_to"] as? [String: Any])?["event_id"] as? String
        isVideo = content["m.call.intent"] as? String == "video"
    }

    private static let memberType = "org.matrix.msc3401.call.member"
    private static let declineTypes: Set<String> = ["org.matrix.msc4310.rtc.decline", "m.rtc.decline"]

    /// The `/context` filter of a ring: its call members as state, the declines after it.
    static let contextFilter = #"{"types":["org.matrix.msc3401.call.member","org.matrix.msc4310.rtc.decline","m.rtc.decline"]}"#

    /// From the `/context` of the ring, as `CallRingTracker` does: the caller did not leave an empty
    /// call, and no device of the receiver joined it or declined the ring. Without the state, it rings.
    static func stillRings(context: [String: Any], ringID: String, callerID: String, callerMembershipID: String?,
                           receiverID: String, now: Date = Date()) -> Bool {
        guard let state = context["state"] as? [[String: Any]] else { return true }
        let members = state.filter { $0["type"] as? String == memberType }
        let live = members.filter { isLive($0, now: now) }
        if live.contains(where: { $0["sender"] as? String == receiverID }) {
            return false
        }
        // As `_callerLeft`: only a membership of the caller other than the ring's is a leave.
        if live.isEmpty, let callerMembershipID, members.contains(where: {
            $0["sender"] as? String == callerID && $0["event_id"] as? String != callerMembershipID
        }) {
            return false
        }
        let after = context["events_after"] as? [[String: Any]] ?? []
        return !after.contains { event in
            declineTypes.contains(event["type"] as? String ?? "")
                && event["sender"] as? String == receiverID
                && ((event["content"] as? [String: Any])?["m.relates_to"] as? [String: Any])?["event_id"] as? String == ringID
        }
    }

    /// Left or expired memberships have no `device_id` or ran past `expires`, counted from `created_ts`.
    private static func isLive(_ member: [String: Any], now: Date) -> Bool {
        guard let content = member["content"] as? [String: Any], content["device_id"] is String else { return false }
        guard let expires = content["expires"] as? Int,
              let createdAt = content["created_ts"] as? Int ?? member["origin_server_ts"] as? Int else { return true }
        return Date(timeIntervalSince1970: TimeInterval(createdAt + expires) / 1000) >= now
    }

    private static func mentionsOnlyOthers(_ content: [String: Any], receiverID: String) -> Bool {
        guard let mentions = content["m.mentions"] as? [String: Any], mentions["room"] as? Bool != true,
              let userIDs = mentions["user_ids"] as? [String], !userIDs.isEmpty else {
            return false
        }
        return !userIDs.contains(receiverID)
    }
}
