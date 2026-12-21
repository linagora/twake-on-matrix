import 'dart:async';

import 'package:matrix/matrix_api_lite/utils/logs.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/contact/entities/personal_contact.dart';
import 'package:twake_chat/domain/contact/exceptions/personal_contact_exception.dart';
import 'package:twake_chat/domain/contact/services/contact_sync_service.dart';
import 'package:twake_chat/pages/contacts_tab/providers/contacts_providers.dart';
import 'package:twake_chat/pages/contacts_tab/providers/personal_contact_providers.dart';
import 'package:twake_chat/pages/contacts_tab/states/edit_contact_state.dart';

part 'edit_contact_controller.g.dart';

@riverpod
class EditContactController extends _$EditContactController {
  @override
  EditContactState build(String matrixId) => const EditContactState.editing();

  Future<bool> save(PersonalContact contact, String name) async {
    if (state is EditContactSaving) return false;
    _moveTo(const EditContactState.saving());
    final link = ref.keepAlive();
    EditContactState outcome = const EditContactState.editing();
    try {
      final userId = ref.read(currentUserIdProvider);
      final service = userId == null
          ? null
          : ref.read(contactSyncServiceProvider(userId));
      final broadcaster = ref
          .read(addressBookBroadcasterProvider)
          .pinnedToActiveAccount();
      final saved = await ref
          .read(renameContactUseCaseProvider)
          .execute(contact, name);
      if (saved != null) {
        if (service != null) {
          unawaited(_logFailure(_renameInStore(service, saved)));
        }
        unawaited(_logFailure(broadcaster.notifyOtherDevices()));
        _refetchSavedContactAfterRename();
      }
      return true;
    } on PersonalContactException catch (error) {
      outcome = EditContactState.failed(error);
      return false;
    } finally {
      _moveTo(outcome);
      link.close();
    }
  }

  void _moveTo(EditContactState next) {
    if (ref.mounted) state = next;
  }

  void _refetchSavedContactAfterRename() {
    if (ref.mounted) ref.invalidate(personalContactProvider(matrixId));
  }

  Future<void> _renameInStore(ContactSyncService service, String name) async {
    await service.renameContact(matrixId, name);
    await service.refresh();
  }

  Future<void> _logFailure(Future<void> task) async {
    try {
      await task;
    } on Exception catch (exception, stackTrace) {
      Logs().w('EditContactController::save', exception, stackTrace);
    }
  }
}
