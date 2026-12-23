import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/shared_chats/datasources_impl/shared_chats_datasource_impl.provider.dart';
import 'package:twake_chat/domain/shared_chats/usecases/watch_shared_chats_usecase.dart';

part 'watch_shared_chats_usecase.provider.g.dart';

@riverpod
WatchSharedChatsUseCase watchSharedChatsUseCase(Ref ref) =>
    WatchSharedChatsUseCase(ref.watch(sharedChatsSourceProvider));
