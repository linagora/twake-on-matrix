import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/presence/repositories/presence_repository_impl.provider.dart';
import 'package:twake_chat/domain/presence/usecases/publish_do_not_disturb_usecase.dart';

part 'publish_do_not_disturb_usecase.provider.g.dart';

@riverpod
PublishDoNotDisturbUseCase publishDoNotDisturbUseCase(Ref ref) =>
    PublishDoNotDisturbUseCase(ref.watch(presenceRepositoryProvider));
