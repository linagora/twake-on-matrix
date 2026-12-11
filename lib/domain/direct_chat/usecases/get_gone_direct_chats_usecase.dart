import 'package:twake_chat/domain/direct_chat/entities/gone_direct_chats.dart';
import 'package:twake_chat/domain/direct_chat/repositories/direct_chat_repository.dart';

class GetGoneDirectChatsUseCase {
  const GetGoneDirectChatsUseCase(this._repository);

  final DirectChatRepository _repository;

  /// The direct chats the other person left: their people are hidden from
  /// the contact lists and pickers, the chats from the suggestions.
  GoneDirectChats execute() => _repository.goneDirectChats();
}
