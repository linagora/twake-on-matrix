import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/group_info/repositories/group_info_repository_impl.provider.dart';
import 'package:twake_chat/domain/group_info/usecases/enable_group_encryption_usecase.dart';

part 'enable_group_encryption_usecase.provider.g.dart';

@riverpod
EnableGroupEncryptionUseCase enableGroupEncryptionUseCase(Ref ref) =>
    EnableGroupEncryptionUseCase(ref.watch(groupInfoRepositoryProvider));
