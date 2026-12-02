import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/saved_messages/repositories/saved_messages_repository.provider.dart';
import 'package:twake_chat/domain/model/activity/activity_item.dart';
import 'package:twake_chat/domain/saved_messages/usecases/watch_saved_activity_usecase.dart';

part 'watch_saved_activity_usecase.provider.g.dart';

@riverpod
WatchSavedActivityUseCase watchSavedActivityUseCase(Ref ref) =>
    WatchSavedActivityUseCase(
      ref.watch(savedMessagesRepositoryProvider),
      ref.watch(savedMessageItemsRepositoryProvider),
    );

@riverpod
Stream<List<ActivityItem>> activitySaved(Ref ref) =>
    ref.watch(watchSavedActivityUseCaseProvider).execute();
