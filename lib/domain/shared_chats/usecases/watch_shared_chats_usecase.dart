import 'package:collection/collection.dart';
import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';
import 'package:twake_chat/domain/shared_chats/sources/shared_chats_source.dart';

class WatchSharedChatsUseCase {
  const WatchSharedChatsUseCase(this._source);

  final SharedChatsSource _source;

  Stream<List<SharedChat>> execute(String userId) => _source
      .watchRoomsWith(userId)
      .map(_select)
      .distinct(const ListEquality<SharedChat>().equals);

  List<SharedChat> _select(List<SharedChat> rooms) => {
    for (final room in rooms)
      if (!_isDirectInDisguise(room)) room.roomId: room,
  }.values.sorted((a, b) => b.lastActivity.compareTo(a.lastActivity));

  bool _isDirectInDisguise(SharedChat room) =>
      room.memberCount == 2 &&
      (!room.hasMessage ||
          !room.isNamed ||
          room.name.toLowerCase() == room.personName.toLowerCase());
}
