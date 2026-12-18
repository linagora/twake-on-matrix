import Foundation
let me = "@bob:localhost"
let now = Date(timeIntervalSince1970: 1_000_000)
func ev(type: String = "org.matrix.msc4075.rtc.notification", sender: String = "@alice:localhost", ageMs: Int = 5_000, content: [String: Any]) -> [String: Any] {
    ["type": type, "sender": sender, "origin_server_ts": 1_000_000_000 - ageMs, "content": content]
}
let ring: [String: Any] = ["notification_type": "ring", "lifetime": 60_000, "m.mentions": [String: Any](), "m.call.intent": "audio"]
var fails = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "PASS" : "FAIL", name); if !ok { fails += 1 } }
check("ring rings", CallRing(event: ev(content: ring), receiverID: me, now: now) != nil)
check("expires from server ts + lifetime", CallRing(event: ev(content: ring), receiverID: me, now: now)?.expiresAt == Date(timeIntervalSince1970: 1_000_055))
check("lapsed ring hidden", CallRing(event: ev(ageMs: 61_000, content: ring), receiverID: me, now: now) == nil)
var long = ring; long["lifetime"] = 600_000
check("lifetime capped at 120 s", CallRing(event: ev(ageMs: 121_000, content: long), receiverID: me, now: now) == nil)
var noLife = ring; noLife.removeValue(forKey: "lifetime")
check("default lifetime 60 s", CallRing(event: ev(ageMs: 59_000, content: noLife), receiverID: me, now: now) != nil && CallRing(event: ev(ageMs: 61_000, content: noLife), receiverID: me, now: now) == nil)
check("own ring hidden", CallRing(event: ev(sender: me, content: ring), receiverID: me, now: now) == nil)
var notif = ring; notif["notification_type"] = "notification"
check("plain notification hidden", CallRing(event: ev(content: notif), receiverID: me, now: now) == nil)
var others = ring; others["m.mentions"] = ["user_ids": ["@carol:localhost"]]
check("names others only: hidden", CallRing(event: ev(content: others), receiverID: me, now: now) == nil)
var mine = ring; mine["m.mentions"] = ["user_ids": ["@carol:localhost", me]]
check("names me: rings", CallRing(event: ev(content: mine), receiverID: me, now: now) != nil)
var room = ring; room["m.mentions"] = ["user_ids": ["@carol:localhost"], "room": true]
check("@room: rings", CallRing(event: ev(content: room), receiverID: me, now: now) != nil)
var video = ring; video["m.call.intent"] = "video"
check("video intent", CallRing(event: ev(content: video), receiverID: me, now: now)?.isVideo == true)
check("legacy call.notify", CallRing(event: ev(type: "org.matrix.msc4075.call.notify", content: ["notify_type": "ring"]), receiverID: me, now: now) != nil)
check("legacy key on new type ignored", CallRing(event: ev(content: ["notify_type": "ring"]), receiverID: me, now: now) == nil)
check("isRingType", CallRing.isRingType("org.matrix.msc4075.rtc.notification") && !CallRing.isRingType("m.room.message") && !CallRing.isRingType(nil))
check("call started without ringing", CallRing.isCallStart(ev(content: notif)))
check("legacy call started without ringing", CallRing.isCallStart(ev(type: "org.matrix.msc4075.call.notify", content: ["notify_type": "notify"])))
check("a ring is not a call start", !CallRing.isCallStart(ev(content: ring)))
check("call start: legacy key on new type ignored", !CallRing.isCallStart(ev(content: ["notify_type": "notify"])))
func notifWith(_ mentions: Any?) -> [String: Any] { var c = notif; c["m.mentions"] = mentions; return c }
check("call start: names me or @room: shown", CallRing.isCallStart(ev(content: notifWith(mine["m.mentions"])), for: me) && CallRing.isCallStart(ev(content: notifWith(room["m.mentions"])), for: me))
check("call start: names others only: hidden", !CallRing.isCallStart(ev(content: notifWith(others["m.mentions"])), for: me))
check("call start: no mentions: shown", CallRing.isCallStart(ev(content: notif), for: me))
check("legacy call start: names others only: hidden", !CallRing.isCallStart(ev(type: "org.matrix.msc4075.call.notify", content: ["notify_type": "notify", "m.mentions": ["user_ids": ["@carol:localhost"]]]), for: me))
check("call start: mention sounds over a silent room rule", CallRing.callStartIsNoisy(mentioned: true, roomRuleSound: false))
check("call start: silent room rule stays silent", !CallRing.callStartIsNoisy(mentioned: false, roomRuleSound: false))
check("call start: room rule with sound sounds", CallRing.callStartIsNoisy(mentioned: false, roomRuleSound: true))
check("call start: no room rule sounds", CallRing.callStartIsNoisy(mentioned: false, roomRuleSound: nil))
check("call start: other type ignored", !CallRing.isCallStart(ev(type: "m.room.message", content: ["notification_type": "notification"])))
let ringID = "$ring"
func member(_ sender: String, device: String? = "DEV", createdMs: Int? = 1_000_000_000 - 10_000, expiresMs: Int? = 14_400_000, sentMs: Int = 1_000_000_000 - 10_000, id: String = "$join") -> [String: Any] {
    var content: [String: Any] = [:]
    if let expiresMs { content["expires"] = expiresMs }
    if let createdMs { content["created_ts"] = createdMs }
    if let device { content["device_id"] = device }
    return ["type": "org.matrix.msc3401.call.member", "event_id": id, "sender": sender, "origin_server_ts": sentMs, "state_key": "_\(sender)_\(device ?? "")_m.call", "content": content]
}
func decline(_ sender: String, type: String = "org.matrix.msc4310.rtc.decline", ring: String = ringID) -> [String: Any] {
    ["type": type, "sender": sender, "content": ["m.relates_to": ["rel_type": "m.reference", "event_id": ring]]]
}
func rings(state: [[String: Any]]?, after: [[String: Any]] = [], relatesTo: String? = "$join") -> Bool {
    var context: [String: Any] = ["events_after": after]
    if let state { context["state"] = state }
    return CallRing.stillRings(context: context, ringID: ringID, callerID: "@alice:localhost", callerMembershipID: relatesTo, receiverID: me, now: now)
}
let caller = member("@alice:localhost")
check("caller still in the call: rings", rings(state: [caller]))
let hungUp = member("@alice:localhost", device: nil, id: "$leave")
check("caller hung up: silent", !rings(state: [hungUp]))
check("caller membership of the ring not live: rings", rings(state: [member("@alice:localhost", device: nil)]))
check("ring with no relation, caller left: rings", rings(state: [hungUp], relatesTo: nil))
check("no call member in the state: rings", rings(state: []))
check("only someone else left, no caller membership: rings", rings(state: [member("@carol:localhost", device: nil, id: "$carol")]))
check("caller left, someone else left: silent", !rings(state: [hungUp, member("@carol:localhost", device: nil, id: "$carol")]))
check("caller membership of the ring expired: rings", rings(state: [member("@alice:localhost", createdMs: 1_000_000_000 - 20_000, expiresMs: 10_000)]))
check("my other device expired: rings", rings(state: [caller, member(me, device: "OTHER", createdMs: 1_000_000_000 - 20_000, expiresMs: 10_000, id: "$mine")]))
check("no created_ts, expired from origin_server_ts: rings", rings(state: [caller, member(me, device: "OTHER", createdMs: nil, expiresMs: 10_000, sentMs: 1_000_000_000 - 20_000, id: "$mine")]))
check("no created_ts, live from origin_server_ts: silent", !rings(state: [caller, member(me, device: "OTHER", createdMs: nil, expiresMs: 30_000, sentMs: 1_000_000_000 - 20_000, id: "$mine")]))
check("no expires: live", !rings(state: [caller, member(me, device: "OTHER", expiresMs: nil, id: "$mine")]))
check("answered on another device of mine: silent", !rings(state: [caller, member(me, device: "OTHER", id: "$mine")]))
check("someone else joined: rings", rings(state: [caller, member("@carol:localhost", id: "$carol")]))
check("declined on another device of mine: silent", !rings(state: [caller], after: [decline(me)]))
check("stable decline: silent", !rings(state: [caller], after: [decline(me, type: "m.rtc.decline")]))
check("someone else declined: rings", rings(state: [caller], after: [decline("@carol:localhost")]))
check("my decline of another ring: rings", rings(state: [caller], after: [decline(me, ring: "$other")]))
check("no state in the answer: rings", rings(state: nil))
print(fails == 0 ? "ALL PASS" : "\(fails) FAILED"); exit(fails == 0 ? 0 : 1)
