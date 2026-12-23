import 'package:collection/collection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/presence/datasources_impl/matrix_own_presence_source.provider.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/domain/presence/repositories/own_status_repository.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'own_status_repository_impl.provider.g.dart';

@Riverpod(keepAlive: true)
OwnStatusRepository ownStatusRepository(Ref ref, String userId) {
  final client = ref
      .watch(accountClientsProvider)
      .firstWhereOrNull((client) => client.userID == userId);
  if (client == null) throw const NoActiveClientException();
  return OwnStatusRepositoryImpl(
    ref.watch(ownStatusDatasourceProvider(client)),
    ref.watch(statusPresetStoreProvider),
    userId,
  );
}
