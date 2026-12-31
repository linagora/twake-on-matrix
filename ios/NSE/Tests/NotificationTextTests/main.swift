import Foundation
let caption = "Here is the plan, can you validate it before noon?"
let quote = "> <@bob:localhost> the plan?\n\n"
func media(_ msgtype: String, body: String?, filename: String? = "plan.png", more: [String: Any] = [:]) -> [String: Any] {
    var content: [String: Any] = ["msgtype": msgtype, "url": "mxc://localhost/abc"]
    if let body = body { content["body"] = body }
    if let filename = filename { content["filename"] = filename }
    return content.merging(more) { _, new in new }
}
let reply: [String: Any] = ["m.relates_to": ["m.in_reply_to": ["event_id": "$question"]]]
var fails = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "PASS" : "FAIL", name); if !ok { fails += 1 } }
check("image with a caption", NotificationText.caption(of: media("m.image", body: caption)) == caption)
check("video with a caption", NotificationText.caption(of: media("m.video", body: caption, filename: "plan.mp4")) == caption)
check("file with a caption", NotificationText.caption(of: media("m.file", body: caption, filename: "plan.pdf")) == caption)
check("caption on several lines keeps its lines", NotificationText.caption(of: media("m.image", body: "Here is the plan.\nCan you validate it?")) == "Here is the plan.\nCan you validate it?")
check("body is the file name: no caption", NotificationText.caption(of: media("m.image", body: "plan.png")) == nil)
check("no filename, as Element sends: no caption", NotificationText.caption(of: media("m.image", body: "plan.png", filename: nil)) == nil)
check("no filename, whatever the body says: no caption", NotificationText.caption(of: media("m.image", body: caption, filename: nil)) == nil)
check("empty body, as Twake Chat sends: no caption", NotificationText.caption(of: media("m.image", body: "")) == nil)
check("blank body: no caption", NotificationText.caption(of: media("m.image", body: " \n ")) == nil)
check("no body at all: no caption", NotificationText.caption(of: media("m.image", body: nil)) == nil)
check("reply with a caption: the quote is dropped", NotificationText.caption(of: media("m.image", body: quote + caption, more: reply)) == caption)
check("reply without a caption: the quote is no caption", NotificationText.caption(of: media("m.image", body: quote, more: reply)) == nil)
check("reply whose text is the file name: no caption", NotificationText.caption(of: media("m.image", body: quote + "plan.png", more: reply)) == nil)
func sdk(_ caption: String?, isReply: Bool = false) -> String? { NotificationText.caption(fromSDK: caption, filename: "plan.png", isReply: isReply) }
check("SDK: a caption", sdk(caption) == caption)
check("SDK: none, empty, blank or the file name: no caption", [nil, "", " \n ", "plan.png"].allSatisfy { sdk($0) == nil })
check("SDK: a reply with a caption: the quote is dropped", sdk(quote + caption, isReply: true) == caption)
check("SDK: a reply without a caption: the quote is no caption", sdk(quote, isReply: true) == nil)
check("SDK: a reply whose text is the file name: no caption", sdk(quote + "plan.png", isReply: true) == nil)
check("SDK: a caption that starts with > and is no reply is kept", sdk("> a quote\n\nhello") == "> a quote\n\nhello")
let edit: [String: Any] = ["m.new_content": ["msgtype": "m.image", "body": "new caption", "filename": "plan.png"]]
check("edit: the new caption", NotificationText.caption(of: media("m.image", body: "* new caption", more: edit)) == "new caption")
let removal: [String: Any] = ["m.new_content": ["msgtype": "m.image", "body": "", "filename": "plan.png"]]
check("edit that removes the caption: no caption", NotificationText.caption(of: media("m.image", body: "* ", more: removal)) == nil)
let innerName: [String: Any] = ["m.new_content": ["msgtype": "m.image", "body": "new caption", "filename": "plan.png"]]
check("edit with the filename only inside: the new caption", NotificationText.caption(of: media("m.image", body: "* new caption", filename: nil, more: innerName)) == "new caption")
let outerName: [String: Any] = ["m.new_content": ["msgtype": "m.image", "body": "new caption"]]
check("edit with the filename only outside: no caption", NotificationText.caption(of: media("m.image", body: "* new caption", more: outerName)) == nil)
check("text body", NotificationText.body(of: ["msgtype": "m.text", "body": "hello"]) == "hello")
check("text body without a body", NotificationText.body(of: ["msgtype": "m.text"]) == nil)
check("text reply: the quote is dropped", NotificationText.body(of: ["msgtype": "m.text", "body": quote + "hello", "m.relates_to": ["m.in_reply_to": ["event_id": "$q"]]]) == "hello")
check("text reply with a quote of several lines", NotificationText.body(of: ["msgtype": "m.text", "body": "> <@bob:localhost> a\n> b\n\nhello", "m.relates_to": ["m.in_reply_to": ["event_id": "$q"]]]) == "hello")
check("text that starts with > and is no reply is kept", NotificationText.body(of: ["msgtype": "m.text", "body": "> a quote\n\nhello"]) == "> a quote\n\nhello")
check("text edit: the new text", NotificationText.body(of: ["msgtype": "m.text", "body": "* new", "m.new_content": ["body": "new"]]) == "new")
print(fails == 0 ? "ALL PASS" : "\(fails) FAILED"); exit(fails == 0 ? 0 : 1)
