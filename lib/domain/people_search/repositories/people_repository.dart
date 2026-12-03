import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/domain/people_search/exceptions/people_search_exception.dart';

abstract class PeopleRepository {
  /// The partners of the joined direct chats, most recent first.
  Future<List<Person>> getRecentPeople({required int limit});

  /// Everyone the user shares a joined room with, and every direct chat
  /// partner, without the user.
  Future<List<Person>> getKnownPeople();

  /// Throws [PeopleDirectorySearchFailedException] when the server fails.
  Future<List<Person>> searchDirectory(String term, {required int limit});
}
