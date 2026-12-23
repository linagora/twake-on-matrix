import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';
import 'package:twake_chat/domain/shared_chats/usecases/watch_shared_chats_usecase.provider.dart';

part 'shared_chats_provider.g.dart';

@riverpod
Stream<List<SharedChat>> sharedChats(Ref ref, String userId) =>
    ref.watch(watchSharedChatsUseCaseProvider).execute(userId);
