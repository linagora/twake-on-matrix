import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/timeline_jump/datasources_impl/timeline_jump_datasource.provider.dart';
import 'package:twake_chat/data/timeline_jump/repositories/timeline_jump_repository_impl.dart';
import 'package:twake_chat/domain/timeline_jump/repositories/timeline_jump_repository.dart';

part 'timeline_jump_repository.provider.g.dart';

@riverpod
TimelineJumpRepository timelineJumpRepository(Ref ref) =>
    TimelineJumpRepositoryImpl(ref.watch(timelineJumpDatasourceProvider));
