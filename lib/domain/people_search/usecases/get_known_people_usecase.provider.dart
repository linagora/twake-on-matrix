import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/people_search/repositories/people_repository_impl.provider.dart';
import 'package:twake_chat/domain/people_search/usecases/get_known_people_usecase.dart';

part 'get_known_people_usecase.provider.g.dart';

@riverpod
GetKnownPeopleUseCase getKnownPeopleUseCase(Ref ref) =>
    GetKnownPeopleUseCase(ref.watch(peopleRepositoryProvider));
