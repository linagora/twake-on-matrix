import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/contact/phonebook/address_book_broadcaster.dart';
import 'package:twake_chat/data/contact/phonebook/renamed_contact_publisher.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';

import '../../../domain/contact/fakes/build_contact_sync_service.dart';
import '../../../domain/contact/fakes/fake_unified_contact_repository.dart';

class _OfflineClient extends Fake implements Client {
  @override
  String get userID => '@me:server';

  @override
  String get deviceID => 'DEVICE';

  @override
  String generateUniqueTransactionId() => 'txn';

  @override
  Future<void> sendToDevice(
    String eventType,
    String txnId,
    Map<String, Map<String, Map<String, dynamic>>> messages,
  ) => Future.error(Exception('offline'));
}

class _UnreadableStore extends FakeUnifiedContactRepository {
  @override
  Future<UnifiedContact?> getByMatrixId(String userId, String matrixId) =>
      Future.error(Exception('store unreadable'));
}

void main() {
  test('a failed store update and notification each warn once', () async {
    Logs().outputEvents.clear();
    final store = _UnreadableStore();
    addTearDown(store.dispose);
    final publisher = RenamedContactPublisher(
      buildContactSyncService(userId: '@me:server', repository: store),
      const AddressBookBroadcaster(_OfflineClient.new),
    );

    await publisher.publish('@bob:server', 'Robert');

    final levels = Logs().outputEvents.map((event) => event.level);
    expect(levels, [Level.warning, Level.warning]);
  });
}
