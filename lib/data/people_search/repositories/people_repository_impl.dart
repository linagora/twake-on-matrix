import 'package:twake_chat/data/people_search/datasources/people_datasource.dart';
import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/domain/people_search/repositories/people_repository.dart';

class PeopleRepositoryImpl implements PeopleRepository {
  const PeopleRepositoryImpl(this._datasource);

  final PeopleDatasource _datasource;

  @override
  Future<List<Person>> getRecentPeople({required int limit}) =>
      _datasource.getRecentPeople(limit: limit);

  @override
  Future<List<Person>> getKnownPeople() => _datasource.getKnownPeople();

  @override
  Future<List<Person>> searchDirectory(String term, {required int limit}) =>
      _datasource.searchDirectory(term, limit: limit);
}
