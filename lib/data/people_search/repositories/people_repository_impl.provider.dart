import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/people_search/datasources_impl/people_datasource_impl.provider.dart';
import 'package:twake_chat/data/people_search/repositories/people_repository_impl.dart';
import 'package:twake_chat/domain/people_search/repositories/people_repository.dart';

part 'people_repository_impl.provider.g.dart';

@riverpod
PeopleRepository peopleRepository(Ref ref) =>
    PeopleRepositoryImpl(ref.watch(peopleDatasourceProvider));
