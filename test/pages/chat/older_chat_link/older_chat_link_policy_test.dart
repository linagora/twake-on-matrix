import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/older_chat_link/older_chat_link_policy.dart';

const _policy = OlderChatLinkPolicy();
const _olderRoomId = '!old:example.org';
const _upgradedCreateContent = <String, Object?>{
  'room_version': '11',
  'predecessor': {'room_id': _olderRoomId, 'event_id': r'$tombstone'},
};

typedef _Case = ({
  String name,
  bool isThread,
  bool? canRequestHistory,
  Map<String, Object?>? createContent,
  OlderChatOpening? olderRoomOpening,
  String? expected,
});

_Case _case(
  String name, {
  required String? expected,
  bool isThread = false,
  bool? canRequestHistory = false,
  Map<String, Object?>? createContent = _upgradedCreateContent,
  OlderChatOpening? olderRoomOpening = OlderChatOpening.room,
}) => (
  name: name,
  isThread: isThread,
  canRequestHistory: canRequestHistory,
  createContent: createContent,
  olderRoomOpening: olderRoomOpening,
  expected: expected,
);

final List<_Case> _cases = [
  _case(
    'shows the older room once the start of history is reached',
    expected: _olderRoomId,
  ),
  _case(
    'shows the older room when the predecessor has no event id',
    createContent: {
      'predecessor': {'room_id': _olderRoomId},
    },
    expected: _olderRoomId,
  ),
  _case(
    'shows an older room that opens in the archive',
    olderRoomOpening: OlderChatOpening.archive,
    expected: _olderRoomId,
  ),
  _case(
    'shows nothing when the older room cannot be opened',
    olderRoomOpening: null,
    expected: null,
  ),
  _case(
    'shows nothing for a room that has no predecessor',
    createContent: {'room_version': '11'},
    expected: null,
  ),
  _case(
    'shows nothing when the create event is not loaded',
    createContent: null,
    expected: null,
  ),
  _case(
    'shows nothing for a predecessor without a room id',
    createContent: {
      'predecessor': {'event_id': r'$tombstone'},
    },
    expected: null,
  ),
  _case(
    'shows nothing for a predecessor with an empty room id',
    createContent: {
      'predecessor': {'room_id': ''},
    },
    expected: null,
  ),
  _case(
    'shows nothing for a predecessor whose room id is not text',
    createContent: {
      'predecessor': {'room_id': 42},
    },
    expected: null,
  ),
  _case(
    'shows nothing while older history can still load',
    canRequestHistory: true,
    expected: null,
  ),
  _case(
    'shows nothing before the timeline is loaded',
    canRequestHistory: null,
    expected: null,
  ),
  _case('shows nothing inside a thread', isThread: true, expected: null),
];

void main() {
  group('olderRoomIdToShow', () {
    for (final testCase in _cases) {
      test(testCase.name, () {
        final roomId = _policy.olderRoomIdToShow(
          isThread: testCase.isThread,
          canRequestHistory: testCase.canRequestHistory,
          createContent: testCase.createContent,
          openingOf: (_) => testCase.olderRoomOpening,
        );

        expect(roomId, testCase.expected);
      });
    }

    test('asks how to open the predecessor room', () {
      final askedRoomIds = <String>[];

      _policy.olderRoomIdToShow(
        isThread: false,
        canRequestHistory: false,
        createContent: _upgradedCreateContent,
        openingOf: (roomId) {
          askedRoomIds.add(roomId);
          return OlderChatOpening.room;
        },
      );

      expect(askedRoomIds, [_olderRoomId]);
    });
  });
}
