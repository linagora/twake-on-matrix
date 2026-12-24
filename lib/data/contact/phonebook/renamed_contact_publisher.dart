import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/contact/phonebook/address_book_broadcaster.dart';
import 'package:twake_chat/domain/contact/services/contact_sync_service.dart';

class RenamedContactPublisher {
  const RenamedContactPublisher(this._service, this._broadcaster);

  final ContactSyncService? _service;
  final AddressBookBroadcaster _broadcaster;

  Future<void> publish(String matrixId, String name) => Future.wait([
    _logFailure(_renameInStore(matrixId, name)),
    _logFailure(_broadcaster.notifyOtherDevices()),
  ]);

  Future<void> _renameInStore(String matrixId, String name) async {
    await _service?.renameContact(matrixId, name);
    await _service?.refresh();
  }

  Future<void> _logFailure(Future<void> task) async {
    try {
      await task;
    } on Exception catch (exception, stackTrace) {
      Logs().w('RenamedContactPublisher::publish', exception, stackTrace);
    }
  }
}
