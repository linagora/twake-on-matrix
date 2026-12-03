import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/sync_update_extension.dart';

BasicEvent _accountData(String type) =>
    BasicEvent(type: type, content: const {});

void main() {
  _changesPushRulesTests();
  _changesFullyReadTests();
}

void _changesPushRulesTests() {
  final cases = <({String name, List<BasicEvent>? accountData, bool expected})>[
    (
      name: 'is true when the sync carries the push rules',
      accountData: [_accountData(EventTypes.PushRules)],
      expected: true,
    ),
    (
      name: 'is true when the push rules come with other account data',
      accountData: [
        _accountData('m.direct'),
        _accountData(EventTypes.PushRules),
      ],
      expected: true,
    ),
    (
      name: 'is false when the sync carries other account data only',
      accountData: [_accountData('m.direct')],
      expected: false,
    ),
    (
      name: 'is false when the sync has no account data',
      accountData: null,
      expected: false,
    ),
  ];

  group('SyncUpdate.changesPushRules', () {
    for (final testCase in cases) {
      test(testCase.name, () {
        final sync = SyncUpdate(
          nextBatch: 'batch',
          accountData: testCase.accountData,
        );

        expect(sync.changesPushRules, testCase.expected);
      });
    }
  });
}

void _changesFullyReadTests() {
  const roomId = '!room:example.org';
  const otherRoomId = '!other:example.org';
  final fullyRead = _accountData(ReceiptType.mFullyRead.name);

  final fullyReadCases =
      <({String name, Map<String, JoinedRoomUpdate>? join, bool expected})>[
        (
          name: 'is true when the room account data carries the read marker',
          join: {
            roomId: JoinedRoomUpdate(
              accountData: [_accountData('m.tag'), fullyRead],
            ),
          },
          expected: true,
        ),
        (
          name: 'is false when the read marker belongs to another room',
          join: {
            otherRoomId: JoinedRoomUpdate(accountData: [fullyRead]),
          },
          expected: false,
        ),
        (
          name: 'is false when the room account data has no read marker',
          join: {
            roomId: JoinedRoomUpdate(accountData: [_accountData('m.tag')]),
          },
          expected: false,
        ),
        (
          name: 'is false when the sync has no joined rooms',
          join: null,
          expected: false,
        ),
      ];

  group('SyncUpdate.changesFullyRead', () {
    for (final testCase in fullyReadCases) {
      test(testCase.name, () {
        final sync = SyncUpdate(
          nextBatch: 'batch',
          rooms: RoomsUpdate(join: testCase.join),
        );

        expect(sync.changesFullyRead(roomId), testCase.expected);
      });
    }
  });
}
