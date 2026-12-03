import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/people_search/datasources_impl/people_datasource_impl.dart';
import 'package:twake_chat/domain/people_search/exceptions/people_search_exception.dart';

class _FakeClient extends Fake implements Client {
  _FakeClient({this.results = const [], this.error});

  final List<Profile> results;
  final Exception? error;

  @override
  String? get userID => '@me:server';

  @override
  List<Room> get rooms => const [];

  @override
  Future<SearchUserDirectoryResponse> searchUserDirectory(
    String searchTerm, {
    int? limit,
  }) async {
    if (error != null) throw error!;
    return SearchUserDirectoryResponse(limited: false, results: results);
  }
}

void main() {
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
