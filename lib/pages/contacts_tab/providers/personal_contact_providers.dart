import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/contact/phonebook/renamed_contact_publisher.dart';
import 'package:twake_chat/data/contact/repositories/personal_contact_repository_impl.provider.dart';
import 'package:twake_chat/domain/contact/entities/personal_contact.dart';
import 'package:twake_chat/pages/contacts_tab/providers/contacts_providers.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';

part 'personal_contact_providers.g.dart';

@riverpod
RenamedContactPublisher renamedContactPublisher(Ref ref) {
  final userId = ref.watch(currentUserIdProvider);
  return RenamedContactPublisher(
    userId == null ? null : ref.watch(contactSyncServiceProvider(userId)),
    ref.watch(addressBookBroadcasterProvider).pinnedToActiveAccount(),
  );
}

@riverpod
Future<PersonalContact?> personalContact(Ref ref, String matrixId) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null || userId == matrixId) return null;
  ref.watch(unifiedContactProvider(matrixId));
  final repository = ref.watch(personalContactRepositoryProvider);
  try {
    return await repository.findByMatrixId(matrixId);
  } on Exception {
    return null;
  }
}
