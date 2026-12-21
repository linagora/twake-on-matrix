import 'package:matrix/matrix_api_lite/utils/logs.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/contact/datasources/personal_contact_datasource.dart';
import 'package:twake_chat/data/contact/datasources_impl/personal_contact_datasource_impl.dart';
import 'package:twake_chat/data/contact/repositories/personal_contact_repository_impl.dart';
import 'package:twake_chat/domain/contact/entities/personal_contact.dart';
import 'package:twake_chat/domain/contact/repositories/personal_contact_repository.dart';
import 'package:twake_chat/domain/contact/usecases/rename_contact_usecase.dart';
import 'package:twake_chat/pages/contacts_tab/providers/contacts_providers.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';
import 'package:twake_chat/data/network/dio_client.provider.dart';

part 'personal_contact_providers.g.dart';

@Riverpod(keepAlive: true)
PersonalContactDatasource personalContactDatasource(Ref ref) =>
    PersonalContactDatasourceImpl(ref.watch(tomDioClientProvider));

@Riverpod(keepAlive: true)
PersonalContactRepository personalContactRepository(Ref ref) =>
    PersonalContactRepositoryImpl(ref.watch(personalContactDatasourceProvider));

@Riverpod(keepAlive: true)
RenameContactUseCase renameContactUseCase(Ref ref) =>
    RenameContactUseCase(ref.watch(personalContactRepositoryProvider));

@riverpod
Future<PersonalContact?> personalContact(Ref ref, String matrixId) async {
  try {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null || userId == matrixId) return null;
    ref.watch(unifiedContactProvider(matrixId));
    return await ref
        .watch(personalContactRepositoryProvider)
        .findByMatrixId(matrixId);
  } on Exception catch (exception, stackTrace) {
    Logs().w('personalContact: lookup failed', exception, stackTrace);
    return null;
  }
}
