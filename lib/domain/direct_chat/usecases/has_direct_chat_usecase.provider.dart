import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/direct_chat/repositories/direct_chat_repository_impl.provider.dart';
import 'package:twake_chat/domain/direct_chat/usecases/has_direct_chat_usecase.dart';

part 'has_direct_chat_usecase.provider.g.dart';

@riverpod
HasDirectChatUseCase hasDirectChatUseCase(Ref ref) =>
    HasDirectChatUseCase(ref.watch(directChatRepositoryProvider));
