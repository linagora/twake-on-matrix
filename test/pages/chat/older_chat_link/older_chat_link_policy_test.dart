import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/older_chat_link/older_chat_link_policy.dart';

const _policy = OlderChatLinkPolicy();
const _olderRoomId = '!old:example.org';
const _upgradedCreateContent = <String, Object?>{
  'room_version': '11',
  'predecessor': {'room_id': _olderRoomId, 'event_id': r'$tombstone'},
};

bool _knowsOlderRoom(String roomId) => roomId == _olderRoomId;

bool _knowsNoRoom(String roomId) => false;

void main() {
  test('shows the older room once the start of history is reached', () {
    final roomId = _policy.olderRoomIdToShow(
      reachedStartOfHistory: true,
      createContent: _upgradedCreateContent,
      isKnownRoom: _knowsOlderRoom,
    );

    expect(roomId, _olderRoomId);
  });

  test('shows the older room when the predecessor has no event id', () {
    final roomId = _policy.olderRoomIdToShow(
      reachedStartOfHistory: true,
      createContent: const {
        'predecessor': {'room_id': _olderRoomId},
      },
      isKnownRoom: _knowsOlderRoom,
    );

    expect(roomId, _olderRoomId);
  });

  test('shows nothing for a room that has no predecessor', () {
    final roomId = _policy.olderRoomIdToShow(
      reachedStartOfHistory: true,
      createContent: const {'room_version': '11'},
      isKnownRoom: _knowsOlderRoom,
    );

    expect(roomId, isNull);
  });

  test('shows nothing when the create event is not loaded', () {
    final roomId = _policy.olderRoomIdToShow(
      reachedStartOfHistory: true,
      createContent: null,
      isKnownRoom: _knowsOlderRoom,
    );

    expect(roomId, isNull);
  });

  test('shows nothing for a predecessor without a room id', () {
    final roomId = _policy.olderRoomIdToShow(
      reachedStartOfHistory: true,
      createContent: const {
        'predecessor': {'event_id': r'$tombstone'},
      },
      isKnownRoom: _knowsOlderRoom,
    );

    expect(roomId, isNull);
  });

  test('shows nothing when the client does not know the older room', () {
    final roomId = _policy.olderRoomIdToShow(
      reachedStartOfHistory: true,
      createContent: _upgradedCreateContent,
      isKnownRoom: _knowsNoRoom,
    );

    expect(roomId, isNull);
  });

  test('shows nothing while older history can still load', () {
    final roomId = _policy.olderRoomIdToShow(
      reachedStartOfHistory: false,
      createContent: _upgradedCreateContent,
      isKnownRoom: _knowsOlderRoom,
    );

    expect(roomId, isNull);
  });
}
