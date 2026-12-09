/// The direct chats the other person left.
class GoneDirectChats {
  const GoneDirectChats({this.peerIds = const {}, this.roomIds = const {}});

  /// The people of such a chat who share no live direct chat with the user.
  final Set<String> peerIds;

  /// Every such chat, a person with a live chat elsewhere included.
  final Set<String> roomIds;
}
