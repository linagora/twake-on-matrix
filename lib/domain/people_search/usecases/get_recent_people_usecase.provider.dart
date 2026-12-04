import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/people_search/repositories/people_repository_impl.provider.dart';
import 'package:twake_chat/domain/people_search/usecases/get_recent_people_usecase.dart';

part 'get_recent_people_usecase.provider.g.dart';

@riverpod
GetRecentPeopleUseCase getRecentPeopleUseCase(Ref ref) =>
    GetRecentPeopleUseCase(ref.watch(peopleRepositoryProvider));
