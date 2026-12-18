import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/connection/datasources_impl/connection_datasource_impl.provider.dart';
import 'package:twake_chat/data/connection/repositories/connection_repository_impl.dart';
import 'package:twake_chat/domain/connection/repositories/connection_repository.dart';

part 'connection_repository_impl.provider.g.dart';

@riverpod
ConnectionRepository connectionRepository(Ref ref) =>
    ConnectionRepositoryImpl(ref.watch(connectionDatasourceProvider));
