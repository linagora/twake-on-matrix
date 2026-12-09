import 'package:twake_chat/domain/direct_chat/entities/gone_direct_chats.dart';
import 'package:twake_chat/data/direct_chat/datasources/direct_chat_datasource.dart';
import 'package:twake_chat/domain/direct_chat/repositories/direct_chat_repository.dart';

class DirectChatRepositoryImpl implements DirectChatRepository {
  const DirectChatRepositoryImpl(this._datasource);

  final DirectChatDatasource _datasource;

  @override
  Future<String> createDirectChat({required String contactMxId}) =>
      _datasource.createDirectChat(contactMxId: contactMxId);

  @override
  bool isUsableDirectChat({
    required String roomId,
    required String contactMxId,
  }) =>
      _datasource.isUsableDirectChat(roomId: roomId, contactMxId: contactMxId);

  @override
  String? findDirectChat({required String contactMxId}) =>
      _datasource.findDirectChat(contactMxId: contactMxId);

  @override
  String? findGoneDirectChat({required String contactMxId}) =>
      _datasource.findGoneDirectChat(contactMxId: contactMxId);

  @override
  Future<bool> inviteBack({
    required String roomId,
    required String contactMxId,
  }) => _datasource.inviteBack(roomId: roomId, contactMxId: contactMxId);

  @override
  Future<bool> isUnknownUser({required String contactMxId}) =>
      _datasource.isUnknownUser(contactMxId: contactMxId);

  @override
  bool isIgnoredUser({required String contactMxId}) =>
      _datasource.isIgnoredUser(contactMxId: contactMxId);

  @override
  GoneDirectChats goneDirectChats() => _datasource.goneDirectChats();
}
