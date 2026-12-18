import 'package:twake_chat/domain/model/call/call_models.dart';
import 'package:twake_chat/domain/model/call/call_person.dart';
import 'package:twake_chat/domain/repository/call/call_repository.dart';

class WatchCallPeopleUseCase {
  const WatchCallPeopleUseCase(this._repository);

  final CallRepository _repository;

  Stream<List<CallPerson>> execute(String roomId) =>
      _repository.watchPeople(CallRoom(roomId));
}
