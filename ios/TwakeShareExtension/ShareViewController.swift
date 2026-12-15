import Intents
import receive_sharing_intent

class ShareViewController: RSIShareViewController {
    override func viewDidLoad() {
        if let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupId") as? String,
           let defaults = UserDefaults(suiteName: group) {
            let id = (extensionContext?.intent as? INSendMessageIntent)?.conversationIdentifier
            let pending = defaults.stringArray(forKey: "twakeShareTargetIds") ?? []
            defaults.set(pending + [id ?? ""], forKey: "twakeShareTargetIds")
        }
        super.viewDidLoad()
    }
}
