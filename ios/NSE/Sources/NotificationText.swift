import Foundation

/// What a notification says of a `m.room.message`, read from its raw content.
/// Mirrors `Event.calcNotificationBody` of the app (DECISION.md D72).
enum NotificationText {
    /// The text of a message: from its last edit when there is one, without the quote of a reply.
    static func body(of content: [String: Any]) -> String? {
        let edited = content["m.new_content"] as? [String: Any]
        if let body = edited?["body"] as? String { return body }
        guard let body = content["body"] as? String else { return nil }
        let isReply = (content["m.relates_to"] as? [String: Any])?["m.in_reply_to"] != nil
        return isReply ? withoutQuoteFallback(body) : body
    }

    /// The caption of an image, a video or a file, nil when it has none.
    /// `body` is a caption only when `filename` is there and differs from it (Matrix 1.10): a client
    /// without captions puts the file name in `body` and sends no `filename`, and Twake Chat sends
    /// an empty `body` for a file without a caption.
    static func caption(of content: [String: Any]) -> String? {
        let shown = content["m.new_content"] as? [String: Any] ?? content
        guard let filename = shown["filename"] as? String,
              let text = body(of: content) else { return nil }
        return isCaption(text, besides: filename) ? text : nil
    }

    /// The same from the caption that the Rust SDK gives, which holds the quote of a reply:
    /// the SDK cuts it off text messages alone.
    static func caption(fromSDK caption: String?, filename: String, isReply: Bool) -> String? {
        guard let caption = caption else { return nil }
        let text = isReply ? withoutQuoteFallback(caption) : caption
        return isCaption(text, besides: filename) ? text : nil
    }

    private static func isCaption(_ text: String, besides filename: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text != filename
    }

    /// A reply body starts with the quoted lines ("> ..."), then a blank line, then the real text.
    private static func withoutQuoteFallback(_ body: String) -> String {
        let lines = body.components(separatedBy: "\n")
        guard lines.first?.hasPrefix("> ") == true,
              let blank = lines.firstIndex(of: "") else { return body }
        return lines[(blank + 1)...].joined(separator: "\n")
    }
}
