import Intents
import receive_sharing_intent

class ShareViewController: RSIShareViewController {
    // The chat picked in the share sheet arrives as the conversation of a
    // message intent; the app reads it from the shared group once. Each launch
    // replaces what the last one left: a share with no chat picked must never
    // go to an older pick.
    override func viewDidLoad() {
        if let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupId") as? String,
           let defaults = UserDefaults(suiteName: group) {
            if let id = (extensionContext?.intent as? INSendMessageIntent)?.conversationIdentifier {
                defaults.set(id, forKey: "twakeShareTargetId")
            } else {
                defaults.removeObject(forKey: "twakeShareTargetId")
            }
        }
        super.viewDidLoad()
    }
}
