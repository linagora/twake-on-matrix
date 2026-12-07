import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/direct_chat/usecases/find_direct_chat_usecase.provider.dart';
import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/domain/people_search/usecases/get_known_people_usecase.provider.dart';
import 'package:twake_chat/domain/people_search/usecases/get_recent_people_usecase.provider.dart';
import 'package:twake_chat/domain/people_search/usecases/search_people_directory_usecase.provider.dart';

part 'people_search_providers.g.dart';

@riverpod
Future<List<Person>> recentPeople(Ref ref) =>
    ref.watch(getRecentPeopleUseCaseProvider).execute();

@riverpod
Future<List<Person>> knownPeople(Ref ref) =>
    ref.watch(getKnownPeopleUseCaseProvider).execute();

@riverpod
Future<List<Person>> directoryPeople(Ref ref, String term) async {
  final useCase = ref.watch(searchPeopleDirectoryUseCaseProvider);
  final debounce = Completer<void>();
  final timer = Timer(const Duration(milliseconds: 300), debounce.complete);
  ref.onDispose(timer.cancel);
  await debounce.future;
  if (!ref.mounted) return const [];
  return useCase.execute(term);
}

@riverpod
Future<bool> hasDirectChat(Ref ref, String matrixId) async =>
    await ref
        .watch(findDirectChatUseCaseProvider)
        .execute(contactMxId: matrixId) !=
    null;
