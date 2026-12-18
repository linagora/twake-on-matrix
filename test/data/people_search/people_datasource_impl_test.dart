import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/people_search/datasources_impl/people_datasource_impl.dart';
import 'package:twake_chat/domain/people_search/exceptions/people_search_exception.dart';

class _FakeClient extends Fake implements Client {
  _FakeClient({this.results = const [], this.error, this.rooms = const []});

  final List<Profile> results;
  final Exception? error;

  @override
  final List<Room> rooms;

  @override
  String? get userID => '@me:server';

  @override
  Future<SearchUserDirectoryResponse> searchUserDirectory(
    String searchTerm, {
    int? limit,
  }) async {
    if (error != null) throw error!;
    return SearchUserDirectoryResponse(limited: false, results: results);
  }
}

class _FakeRoom extends Fake implements Room {
  _FakeRoom({
    this.partner,
    this.members = const [],
    int receivedAt = 0,
    this.membership = Membership.join,
  }) : latestEventReceivedTime = DateTime.fromMillisecondsSinceEpoch(
         receivedAt,
       );

  final String? partner;
  final List<String> members;

  @override
  Membership membership;

  @override
  final DateTime latestEventReceivedTime;

  @override
  String? get directChatMatrixID => partner;

  @override
  bool get isDirectChat => partner != null;

  @override
  User unsafeGetUserFromMemoryOrFallback(String mxID) =>
      User(mxID, displayName: mxID.substring(1, 2).toUpperCase(), room: this);

  @override
  List<User> getParticipants([
    List<Membership> membershipFilter = const [Membership.join],
  ]) => [for (final id in members) User(id, displayName: id, room: this)];
}

void main() {
  group('PeopleDatasourceImpl.getRecentPeople', () {
    test('ordersByLatestActivity_onePlacePerPartner', () async {
      final datasource = PeopleDatasourceImpl(
        _FakeClient(
          rooms: [
            _FakeRoom(partner: '@bob:server', receivedAt: 1),
            _FakeRoom(partner: '@ann:server', receivedAt: 3),
            _FakeRoom(partner: '@bob:server', receivedAt: 2),
            _FakeRoom(partner: '@cid:server', receivedAt: 0),
          ],
        ),
      );

      final people = await datasource.getRecentPeople(limit: 2);

      expect(people.map((p) => p.matrixId), ['@ann:server', '@bob:server']);
    });

    test('skipsTheUserAndLeftRooms', () async {
      final datasource = PeopleDatasourceImpl(
        _FakeClient(
          rooms: [
            _FakeRoom(partner: '@me:server', receivedAt: 3),
            _FakeRoom(
              partner: '@gone:server',
              receivedAt: 2,
              membership: Membership.leave,
            ),
            _FakeRoom(partner: '@ann:server', receivedAt: 1),
            _FakeRoom(members: ['@group:server'], receivedAt: 4),
          ],
        ),
      );

      final people = await datasource.getRecentPeople(limit: 8);

      expect(people.map((p) => p.matrixId), ['@ann:server']);
    });
  });

  group('PeopleDatasourceImpl.getKnownPeople', () {
    test('listsMembersAndPartnersOnce_withoutTheUser', () async {
      final datasource = PeopleDatasourceImpl(
        _FakeClient(
          rooms: [
            _FakeRoom(members: ['@me:server', '@ann:server', '@bob:server']),
            _FakeRoom(members: ['@ann:server'], partner: '@ann:server'),
            _FakeRoom(partner: '@cid:server'),
            _FakeRoom(partner: '@me:server'),
          ],
        ),
      );

      final people = await datasource.getKnownPeople();

      expect(people.map((p) => p.matrixId), [
        '@ann:server',
        '@bob:server',
        '@cid:server',
      ]);
    });
  });

  group('PeopleDatasourceImpl.searchDirectory', () {
    test('returnsTheMatches_withoutTheUser', () async {
      final datasource = PeopleDatasourceImpl(
        _FakeClient(
          results: [
            Profile(userId: '@me:server', displayName: 'Me'),
            Profile(userId: '@emma:server', displayName: 'Emma'),
          ],
        ),
      );

      final people = await datasource.searchDirectory('e', limit: 10);

      expect(people.map((p) => p.matrixId), ['@emma:server']);
      expect(people.single.displayName, 'Emma');
    });

    test('whenTheServerFails_throwsTypedException', () async {
      final datasource = PeopleDatasourceImpl(
        _FakeClient(error: Exception('boom')),
      );

      expect(
        () => datasource.searchDirectory('e', limit: 10),
        throwsA(isA<PeopleDirectorySearchFailedException>()),
      );
    });

    test('withoutAClient_returnsNobody', () async {
      const datasource = PeopleDatasourceImpl(null);

      expect(await datasource.searchDirectory('e', limit: 10), isEmpty);
      expect(await datasource.getKnownPeople(), isEmpty);
      expect(await datasource.getRecentPeople(limit: 8), isEmpty);
    });
  });
}
