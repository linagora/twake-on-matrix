import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/timeline_jump/repositories/timeline_jump_repository.provider.dart';
import 'package:twake_chat/domain/timeline_jump/usecases/find_timeline_jump_event_usecase.dart';

part 'find_timeline_jump_event_usecase.provider.g.dart';

@riverpod
FindTimelineJumpEventUseCase findTimelineJumpEventUseCase(Ref ref) =>
    FindTimelineJumpEventUseCase(ref.watch(timelineJumpRepositoryProvider));
