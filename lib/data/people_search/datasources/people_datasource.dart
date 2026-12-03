import 'package:twake_chat/domain/people_search/entities/person.dart';

abstract class PeopleDatasource {
  Future<List<Person>> getRecentPeople({required int limit});

  Future<List<Person>> getKnownPeople();

  Future<List<Person>> searchDirectory(String term, {required int limit});
}
