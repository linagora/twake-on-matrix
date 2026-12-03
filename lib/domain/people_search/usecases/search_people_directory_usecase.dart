import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/domain/people_search/exceptions/people_search_exception.dart';
import 'package:twake_chat/domain/people_search/repositories/people_repository.dart';

class SearchPeopleDirectoryUseCase {
  const SearchPeopleDirectoryUseCase(this._repository);

  final PeopleRepository _repository;

  /// Throws [PeopleDirectorySearchFailedException] when the server fails.
  Future<List<Person>> execute(String term, {int limit = 10}) =>
      _repository.searchDirectory(term, limit: limit);
}
