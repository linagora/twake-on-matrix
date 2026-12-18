import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/domain/people_search/repositories/people_repository.dart';

class GetRecentPeopleUseCase {
  const GetRecentPeopleUseCase(this._repository);

  final PeopleRepository _repository;

  Future<List<Person>> execute({int limit = 8}) =>
      _repository.getRecentPeople(limit: limit);
}
