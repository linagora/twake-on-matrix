import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/group_info/repositories/group_info_repository_impl.provider.dart';
import 'package:twake_chat/domain/group_info/usecases/watch_room_encryption_usecase.dart';

part 'watch_room_encryption_usecase.provider.g.dart';

@riverpod
WatchRoomEncryptionUseCase watchRoomEncryptionUseCase(Ref ref) =>
    WatchRoomEncryptionUseCase(ref.watch(groupInfoRepositoryProvider));
