import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/edit_history/repositories/edit_history_repository.provider.dart';
import 'package:twake_chat/domain/edit_history/usecases/get_edit_history_usecase.dart';

part 'get_edit_history_usecase.provider.g.dart';

@riverpod
GetEditHistoryUseCase getEditHistoryUseCase(Ref ref, Client client) =>
    GetEditHistoryUseCase(ref.watch(editHistoryRepositoryProvider(client)));
