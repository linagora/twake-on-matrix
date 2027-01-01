import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/group_info/repositories/group_info_repository_impl.provider.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/group_info/usecases/enable_direct_chat_encryption_usecase.dart';
import 'package:twake_chat/domain/group_info/usecases/enable_group_encryption_usecase.provider.dart';

part 'enable_direct_chat_encryption_usecase.provider.g.dart';

@riverpod
EnableDirectChatEncryptionUseCase enableDirectChatEncryptionUseCase(Ref ref) =>
    EnableDirectChatEncryptionUseCase(
      enableEncryption: ref.watch(enableGroupEncryptionUseCaseProvider),
      repository: ref.watch(groupInfoRepositoryProvider),
      scheduledMessages: ref.watch(scheduledMessageSourceProvider),
    );
