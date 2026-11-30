import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/saved_messages/models/saved_messages_content.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';

void main() {
  final savedAt = DateTime.fromMillisecondsSinceEpoch(1764000000000);
  final ref = SavedMessageRef(
    roomId: '!a:example.org',
    eventId: r'$one',
    savedAt: savedAt,
  );

  group('SavedMessagesContent.fromAccountData', () {
    test('reads the entries in the order the web wrote them', () {
      final content = SavedMessagesContent.fromAccountData({
        'messages': [
          {
            'roomId': '!a:example.org',
            'eventId': r'$one',
            'savedAt': 1764000000000,
          },
          {
            'roomId': '!b:example.org',
            'eventId': r'$two',
            'savedAt': 1763000000000.0,
          },
        ],
      });

      expect(content.refs, [
        ref,
        SavedMessageRef(
          roomId: '!b:example.org',
          eventId: r'$two',
          savedAt: DateTime.fromMillisecondsSinceEpoch(1763000000000),
        ),
      ]);
      expect(content.isMalformed, isFalse);
    });

    test('skips the entries with a wrong type and keeps the others', () {
      final content = SavedMessagesContent.fromAccountData({
        'messages': [
          {'roomId': 1, 'eventId': r'$x', 'savedAt': 1},
          {'roomId': '!a:example.org', 'eventId': r'$y', 'savedAt': '1'},
          {'roomId': '!a:example.org', 'savedAt': 1},
          {'roomId': '!a:example.org', 'eventId': r'$z', 'savedAt': 1e300},
          'not an entry',
          null,
          {
            'roomId': '!a:example.org',
            'eventId': r'$one',
            'savedAt': 1764000000000,
          },
        ],
      });

      expect(content.refs, [ref]);
      expect(content.isMalformed, isTrue);
    });

    test('a missing key or missing content reads as empty', () {
      expect(SavedMessagesContent.fromAccountData(null).refs, isEmpty);
      expect(SavedMessagesContent.fromAccountData(null).isMalformed, isFalse);
      expect(SavedMessagesContent.fromAccountData({}).refs, isEmpty);
      expect(SavedMessagesContent.fromAccountData({}).isMalformed, isFalse);
    });

    test('messages that are not a list read as empty and malformed', () {
      final content = SavedMessagesContent.fromAccountData({
        'messages': 'oops',
      });

      expect(content.refs, isEmpty);
      expect(content.isMalformed, isTrue);
    });
  });

  group('SavedMessagesContent.toAccountData', () {
    test('writes the web format and keeps the unknown top-level keys', () {
      final written = SavedMessagesContent.toAccountData(
        {'version': 2, 'messages': <Object?>[]},
        [ref],
      );

      expect(written, {
        'version': 2,
        'messages': [
          {
            'roomId': '!a:example.org',
            'eventId': r'$one',
            'savedAt': 1764000000000,
          },
        ],
      });
    });

    test('keeps after the saved messages the entries it cannot read', () {
      final unreadable = {
        'roomId': '!a:example.org',
        'eventId': r'$two',
        'savedAt': 'yesterday',
      };

      final written = SavedMessagesContent.toAccountData(
        {
          'messages': [unreadable, 'note', 7],
        },
        [ref],
      );

      expect(written['messages'], [
        {
          'roomId': '!a:example.org',
          'eventId': r'$one',
          'savedAt': 1764000000000,
        },
        unreadable,
        'note',
        7,
      ]);
    });

    test('drops an unreadable entry of a message it saves or removes', () {
      final unreadableOne = {
        'roomId': '!a:example.org',
        'eventId': r'$one',
        'savedAt': 'yesterday',
      };
      final readableTwo = {
        'roomId': '!a:example.org',
        'eventId': r'$two',
        'savedAt': 1,
      };
      final unreadableTwo = {...readableTwo, 'savedAt': null};

      final written = SavedMessagesContent.toAccountData(
        {
          'messages': [readableTwo, unreadableOne, unreadableTwo],
        },
        [ref],
      );

      expect(written['messages'], [
        {
          'roomId': '!a:example.org',
          'eventId': r'$one',
          'savedAt': 1764000000000,
        },
      ]);
    });

    test('refuses to replace messages that are not a list', () {
      expect(
        () => SavedMessagesContent.toAccountData(
          {
            'messages': {'from': 'a newer client'},
          },
          [ref],
        ),
        throwsFormatException,
      );
    });

    test('without previous content writes only the messages', () {
      expect(SavedMessagesContent.toAccountData(null, const []), {
        'messages': <Object?>[],
      });
    });
  });
}
