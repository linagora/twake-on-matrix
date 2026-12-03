import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/search/keyword_matcher_cache.dart';
import 'package:twake_chat/utils/search/search_options.dart';

class _Client extends Fake implements Client {}

void main() {
  final room = Room(id: '!room:localhost', client: _Client());
  final matcher = KeywordMatcherCache(
    options: const SearchOptions(diacriticSensitive: false),
  );

  Event textEvent(Map<String, Object?> content) => Event(
    content: {'msgtype': MessageTypes.Text, ...content},
    type: EventTypes.Message,
    eventId: r'$event',
    senderId: '@alice:localhost',
    originServerTs: DateTime(2026),
    room: room,
  );

  group('In-chat search on decrypted events (#1116)', () {
    test('a reply does not match the text it quotes', () {
      final reply = textEvent({
        'body': '> <@alice:localhost> alpha\n\nbeta',
        'format': 'org.matrix.custom.html',
        'formatted_body':
            '<mx-reply><blockquote><a href="https://matrix.to/#/!room:localhost/\$alpha">In reply to</a> '
            '<a href="https://matrix.to/#/@alice:localhost">@alice:localhost</a><br>alpha</blockquote></mx-reply>beta',
        'm.relates_to': {
          'm.in_reply_to': {'event_id': r'$alpha'},
        },
      });

      expect(matcher.matches('alpha', reply.plaintextBody), isFalse);
      expect(matcher.matches('beta', reply.plaintextBody), isTrue);
    });

    test('the quoted message still matches', () {
      final original = textEvent({'body': 'alpha'});

      expect(matcher.matches('alpha', original.plaintextBody), isTrue);
    });
  });
}
