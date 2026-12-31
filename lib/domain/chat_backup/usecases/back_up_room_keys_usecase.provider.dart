import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/chat_backup/repositories/chat_backup_repository_impl.provider.dart';
import 'package:twake_chat/domain/chat_backup/usecases/back_up_room_keys_usecase.dart';

part 'back_up_room_keys_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
BackUpRoomKeysUseCase backUpRoomKeysUseCase(Ref ref) =>
    BackUpRoomKeysUseCase(ref.watch(chatBackupRepositoryProvider));
