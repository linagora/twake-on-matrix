import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/shared_chats/datasources_impl/shared_chats_datasource_impl.provider.dart';
import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';
import 'package:twake_chat/domain/shared_chats/usecases/watch_shared_chats_usecase.dart';

part 'shared_chats_provider.g.dart';

@riverpod
WatchSharedChatsUseCase watchSharedChatsUseCase(Ref ref) =>
    WatchSharedChatsUseCase(ref.watch(sharedChatsSourceProvider));

@riverpod
Stream<List<SharedChat>> sharedChats(Ref ref, String userId) =>
    ref.watch(watchSharedChatsUseCaseProvider).execute(userId);
