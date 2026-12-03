import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/call/usecases/watch_call_people_usecase.provider.dart';
import 'package:twake_chat/domain/model/call/call_person.dart';

part 'call_people_provider.g.dart';

@riverpod
Stream<List<CallPerson>> callPeople(Ref ref, String roomId) =>
    ref.watch(watchCallPeopleUseCaseProvider).execute(roomId);
