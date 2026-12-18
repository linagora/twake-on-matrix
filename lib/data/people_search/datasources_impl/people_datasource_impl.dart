import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/people_search/datasources/people_datasource.dart';
import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/domain/people_search/exceptions/people_search_exception.dart';

class PeopleDatasourceImpl implements PeopleDatasource {
  const PeopleDatasourceImpl(this._client);

  final Client? _client;

  Iterable<Room> get _joinedRooms =>
      _client?.rooms.where((room) => room.membership == Membership.join) ??
      const [];

  @override
  Future<List<Person>> getRecentPeople({required int limit}) async {
    final directRooms =
        _joinedRooms
            .where(
              (room) => room.isDirectChat && room.directChatMatrixID != null,
            )
            .toList()
          ..sort(
            (a, b) =>
                b.latestEventReceivedTime.compareTo(a.latestEventReceivedTime),
          );
    final people = <String, Person>{};
    for (final room in directRooms) {
      if (people.length >= limit) break;
      final matrixId = room.directChatMatrixID!;
      if (matrixId == _client?.userID) continue;
      people.putIfAbsent(
        matrixId,
        () => Person(
          matrixId: matrixId,
          displayName: room
              .unsafeGetUserFromMemoryOrFallback(matrixId)
              .displayName,
        ),
      );
    }
    return people.values.toList();
  }

  @override
  Future<List<Person>> getKnownPeople() async {
    final people = <String, Person>{};
    for (final room in _joinedRooms) {
      for (final user in room.getParticipants()) {
        if (user.id == _client?.userID) continue;
        people.putIfAbsent(
          user.id,
          () => Person(matrixId: user.id, displayName: user.displayName),
        );
      }
      final partner = room.directChatMatrixID;
      if (partner != null && partner != _client?.userID) {
        people.putIfAbsent(partner, () => Person(matrixId: partner));
      }
    }
    return people.values.toList();
  }

  @override
  Future<List<Person>> searchDirectory(
    String term, {
    required int limit,
  }) async {
    final client = _client;
    if (client == null) return const [];
    try {
      final response = await client.searchUserDirectory(term, limit: limit);
      return response.results
          .where((user) => user.userId != client.userID)
          .map(
            (user) =>
                Person(matrixId: user.userId, displayName: user.displayName),
          )
          .toList();
    } on Exception catch (e, s) {
      Logs().w('PeopleDatasourceImpl::searchDirectory() failed', e, s);
      throw PeopleDirectorySearchFailedException(e);
    }
  }
}
