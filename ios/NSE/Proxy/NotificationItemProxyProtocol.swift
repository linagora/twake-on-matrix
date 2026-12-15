//
// Copyright 2022 New Vector Ltd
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
import UserNotifications

protocol NotificationItemProxyProtocol {
    var event: NotificationEvent? { get }

    var eventID: String { get }

    var senderID: String { get }

    var roomID: String { get }

    var receiverID: String { get }

    var senderDisplayName: String? { get }

    var senderAvatarMediaSource: MediaSourceProxy? { get }

    var roomDisplayName: String { get }

    var roomCanonicalAlias: String? { get }

    var roomAvatarMediaSource: MediaSourceProxy? { get }

    var roomJoinedMembers: Int { get }

    var isRoomDirect: Bool { get }

    var isNoisy: Bool { get }

    /// The room is end-to-end encrypted: its notifications never show message content.
    var isRoomEncrypted: Bool { get }

    /// The thread the event replies in, so that a tap opens the thread without loading the event.
    var threadRootID: String? { get }

    /// The raw ring event, decrypted: the SDK content has neither its mentions nor its lifetime.
    var callRingEvent: [String: Any]? { get }

    /// The raw event of a call started without ringing, legacy `call.notify` included.
    var callStartEvent: [String: Any]? { get }
}

extension NotificationItemProxyProtocol {
    // The SDK item does not expose the relation of its event.
    var threadRootID: String? { nil }

    var callRingEvent: [String: Any]? { nil }

    var callStartEvent: [String: Any]? { nil }

    var isDM: Bool {
        isRoomDirect && roomJoinedMembers <= 2
    }
    
    var isEncrypted: Bool {
        guard case .timeline(let event) = self.event,
              case .messageLike(let content) = try? event.content(),
              case .roomEncrypted = content else {
            return false
        }
        return true
    }

    var hasMedia: Bool {
        if (isDM && senderAvatarMediaSource != nil) ||
            (!isDM && roomAvatarMediaSource != nil) {
            return true
        }
        switch event {
        case .invite, .none:
            return false
        case .timeline(let event):
            switch try? event.content() {
            case .state, .none:
                return false
            case .messageLike(content: let content):
                switch content {
                case .roomMessage(messageType: let messageType, inReplyToEventId: _):
                    switch messageType {
                    case .image, .video, .audio:
                        return true
                    default:
                        return false
                    }
                default:
                    return false
                }
            }
        }
    }
}
