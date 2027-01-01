import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/room_notifications/entities/room_notification_prefs.dart';

const _room = '!room:example.org';

RoomNotificationPrefs _prefsOf(Object? rooms) =>
    RoomNotificationPrefs.fromAccountData({'rooms': rooms});

void main() {
  test('no account data: the options are off', () {
    final prefs = RoomNotificationPrefs.fromAccountData(null);

    expect(prefs.badgesEveryMessage(_room), isFalse);
    expect(prefs.roomsBadgingEveryMessage, isEmpty);
    expect(prefs.followsAllThreads(_room), isFalse);
    expect(prefs.roomsFollowingAllThreads, isEmpty);
  });

  test('each option is read room by room, next to the other keys', () {
    final prefs = _prefsOf({
      _room: {'badge_every_message': true, 'mute_until': 1765450800000},
      '!other:example.org': {'follow_all_threads': true},
    });

    expect(prefs.roomsBadgingEveryMessage, [_room]);
    expect(prefs.badgesEveryMessage('!other:example.org'), isFalse);
    expect(prefs.roomsFollowingAllThreads, ['!other:example.org']);
    expect(prefs.followsAllThreads(_room), isFalse);
  });

  for (final value in [false, 'true', 1, null]) {
    test('only true turns an option on, not $value', () {
      final prefs = _prefsOf({
        _room: {'badge_every_message': value, 'follow_all_threads': value},
      });

      expect(prefs.badgesEveryMessage(_room), isFalse);
      expect(prefs.followsAllThreads(_room), isFalse);
    });
  }

  test('a malformed content is ignored', () {
    expect(_prefsOf('rooms').roomsBadgingEveryMessage, isEmpty);
    expect(
      _prefsOf({
        _room: ['badge_every_message'],
      }).roomsBadgingEveryMessage,
      isEmpty,
    );
  });
}
