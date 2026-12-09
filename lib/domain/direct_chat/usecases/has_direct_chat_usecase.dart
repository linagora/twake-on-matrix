import 'package:twake_chat/domain/direct_chat/repositories/direct_chat_repository.dart';

class HasDirectChatUseCase {
  const HasDirectChatUseCase(this._repository);

  final DirectChatRepository _repository;

  /// Whether a live direct chat with [contactMxId] exists. A read only: it
  /// never invites anyone back.
  bool execute({required String contactMxId}) =>
      _repository.findDirectChat(contactMxId: contactMxId) != null;
}
