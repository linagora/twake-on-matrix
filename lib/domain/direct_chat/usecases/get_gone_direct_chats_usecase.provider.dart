import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/direct_chat/repositories/direct_chat_repository_impl.provider.dart';
import 'package:twake_chat/domain/direct_chat/usecases/get_gone_direct_chats_usecase.dart';

part 'get_gone_direct_chats_usecase.provider.g.dart';

@riverpod
GetGoneDirectChatsUseCase getGoneDirectChatsUseCase(Ref ref) =>
    GetGoneDirectChatsUseCase(ref.watch(directChatRepositoryProvider));
