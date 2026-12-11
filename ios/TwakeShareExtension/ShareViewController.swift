import Intents
import receive_sharing_intent

class ShareViewController: RSIShareViewController {
    // The chat picked in the share sheet arrives as the conversation of a
    // message intent; the app reads it from the shared group once.
    override func viewDidLoad() {
        if let id = (extensionContext?.intent as? INSendMessageIntent)?.conversationIdentifier,
           let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupId") as? String {
            UserDefaults(suiteName: group)?.set(id, forKey: "twakeShareTargetId")
        }
        super.viewDidLoad()
    }
}
