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
let sentAt: UInt64 = 1_000_000_000 - 5_000
check("SDK ring before its expiry rings", CallRing.isRinging(sentAt: sentAt, expirationTs: sentAt + 60_000, now: now))
check("SDK ring past its expiry hidden", !CallRing.isRinging(sentAt: sentAt - 60_000, expirationTs: sentAt, now: now))
check("SDK ring capped at 120 s", !CallRing.isRinging(sentAt: sentAt - 120_000, expirationTs: sentAt + 600_000, now: now))
print(fails == 0 ? "ALL PASS" : "\(fails) FAILED"); exit(fails == 0 ? 0 : 1)
