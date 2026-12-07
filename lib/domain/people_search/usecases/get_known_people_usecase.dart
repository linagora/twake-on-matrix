import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/domain/people_search/repositories/people_repository.dart';

class GetKnownPeopleUseCase {
  const GetKnownPeopleUseCase(this._repository);

  final PeopleRepository _repository;

  Future<List<Person>> execute() => _repository.getKnownPeople();
}
