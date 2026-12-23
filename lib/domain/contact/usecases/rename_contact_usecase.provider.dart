import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/contact/repositories/personal_contact_repository_impl.provider.dart';
import 'package:twake_chat/domain/contact/usecases/rename_contact_usecase.dart';

part 'rename_contact_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
RenameContactUseCase renameContactUseCase(Ref ref) =>
    RenameContactUseCase(ref.watch(personalContactRepositoryProvider));
