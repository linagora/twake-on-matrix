import 'package:twake_chat/domain/direct_chat/repositories/direct_chat_repository.dart';

class FindDirectChatUseCase {
  const FindDirectChatUseCase(this._repository);

  final DirectChatRepository _repository;

  /// Returns the id of the direct chat to open with [contactMxId], or null
  /// when a draft has to be started instead. A chat they left stays readable
  /// when their account is gone or they are blocked, and is reopened when
  /// they accept to be invited back; any other failure starts a draft.
  Future<String?> execute({required String contactMxId}) async {
    final liveRoomId = _repository.findDirectChat(contactMxId: contactMxId);
    if (liveRoomId != null) return liveRoomId;
    final goneRoomId = _repository.findGoneDirectChat(contactMxId: contactMxId);
    if (goneRoomId == null) return null;
    // Synapse accepts an invite to a deactivated account: ask the profile first.
    if (await _repository.isUnknownUser(contactMxId: contactMxId)) {
      return goneRoomId;
    }
    // Read after the lookup: they may have been blocked meanwhile.
    if (_repository.isIgnoredUser(contactMxId: contactMxId)) return goneRoomId;
    final invited = await _repository.inviteBack(
      roomId: goneRoomId,
      contactMxId: contactMxId,
    );
    return invited ? goneRoomId : null;
  }
}
