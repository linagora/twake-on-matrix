import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/thread/datasources_impl/thread_move_datasource.provider.dart';
import 'package:twake_chat/data/thread/repositories/thread_move_repository_impl.dart';
import 'package:twake_chat/domain/thread/repositories/thread_move_repository.dart';

part 'thread_move_repository.provider.g.dart';

@riverpod
ThreadMoveRepository threadMoveRepository(Ref ref) =>
    ThreadMoveRepositoryImpl(ref.watch(threadMoveDatasourceProvider));
