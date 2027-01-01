import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/group_info/datasources_impl/group_info_datasource_impl.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/domain/group_info/entities/room_encryption.dart';

import '../direct_chat_fixture.dart';

const _roomId = DirectChatFixture.roomId;
const _offered = RoomEncryption(isEncrypted: false, canEnable: true);
const _refused = RoomEncryption(isEncrypted: false, canEnable: false);
const _encrypted = RoomEncryption(isEncrypted: true, canEnable: false);

Future<RoomEncryption> _encryptionOf(DirectChatFixture chat) =>
    GroupInfoDatasourceImpl(chat.client).watchEncryption(_roomId).first;

void _whoCanEnable() {
  group('watchEncryption', () {
    test('offers encryption at the level the room asks for', () async {
      expect(await _encryptionOf(DirectChatFixture()), _offered);
    });

    test('refuses a member below that level', () async {
      expect(await _encryptionOf(DirectChatFixture(ownLevel: 99)), _refused);
    });

    test('refuses someone who has not joined', () async {
      final chat = DirectChatFixture(membership: Membership.invite);

      expect(await _encryptionOf(chat), _refused);
    });

    test('refuses a device that cannot encrypt', () async {
      expect(
        await _encryptionOf(DirectChatFixture(hasCrypto: false)),
        _refused,
      );
    });

    test('refuses a room anyone can join', () async {
      final chat = DirectChatFixture()..setJoinRule('public');

      expect(await _encryptionOf(chat), _refused);
    });

    test('loads the stored state before offering encryption', () async {
      final chat = DirectChatFixture()
        ..storeHistoryVisibility('world_readable');

      expect(await _encryptionOf(chat), _refused);
    });

    test('shows an encrypted room as on and not changeable', () async {
      expect(await _encryptionOf(DirectChatFixture()..encrypt()), _encrypted);
    });
  });
}

void _changes() {
  group('watchEncryption follows the room', () {
    test('when a sync brings the encryption', () async {
      final chat = DirectChatFixture();
      final seen = <RoomEncryption>[];
      final subscription = GroupInfoDatasourceImpl(
        chat.client,
      ).watchEncryption(_roomId).listen(seen.add);
      await pumpEventQueue();

      chat.sync();
      await pumpEventQueue();
      chat.encrypt();
      chat.sync();
      await pumpEventQueue();

      expect(seen, [_offered, _encrypted]);
      await subscription.cancel();
    });

    test('when a sync takes the permission away', () async {
      final chat = DirectChatFixture();
      final changes = expectLater(
        GroupInfoDatasourceImpl(chat.client).watchEncryption(_roomId),
        emitsInOrder([_offered, _refused]),
      );
      await pumpEventQueue();

      chat.setPowerLevels(ownLevel: 0);
      chat.sync();

      await changes;
    });
  });

  test('watchEncryption fails for an unknown room or no account', () async {
    final datasource = GroupInfoDatasourceImpl(DirectChatFixture().client);

    await expectLater(
      datasource.watchEncryption('!other:hs.test'),
      emitsError(isA<Exception>()),
    );
    await expectLater(
      const GroupInfoDatasourceImpl(null).watchEncryption(_roomId),
      emitsError(isA<NoActiveClientException>()),
    );
  });
}

void main() {
  _whoCanEnable();
  _changes();

  test('enableEncryption writes the encryption state of that room', () async {
    final chat = DirectChatFixture();

    await GroupInfoDatasourceImpl(chat.client).enableEncryption(_roomId);

    final write = chat.writes.single;
    expect(write.roomId, _roomId);
    expect(write.type, EventTypes.Encryption);
    expect(write.stateKey, '');
    expect(write.content, {'algorithm': AlgorithmTypes.megolmV1AesSha2});
  });
}
