import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/chat_backup/repositories/chat_backup_repository_impl.provider.dart';
import 'package:twake_chat/domain/chat_backup/usecases/check_chat_backup_usecase.dart';

part 'check_chat_backup_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
CheckChatBackupUseCase checkChatBackupUseCase(Ref ref) =>
    CheckChatBackupUseCase(ref.watch(chatBackupRepositoryProvider));
