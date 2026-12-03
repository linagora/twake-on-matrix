import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/people_search/repositories/people_repository_impl.provider.dart';
import 'package:twake_chat/domain/people_search/usecases/search_people_directory_usecase.dart';

part 'search_people_directory_usecase.provider.g.dart';

@riverpod
SearchPeopleDirectoryUseCase searchPeopleDirectoryUseCase(Ref ref) =>
    SearchPeopleDirectoryUseCase(ref.watch(peopleRepositoryProvider));
