import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_text_content_extension.dart';

import '../../../fake_client.dart';

void main() {
  late Room room;

  setUpAll(() async {
    room = Room(
      client: await getClient(),
      id: '!test:example.com',
      membership: Membership.join,
    );
  });

  String? htmlOf(String message) =>
      room.getEventContentFromMsgText(message: message)['formatted_body']
          as String?;

  group('a line of dashes or equals under text', () {
    test('stays text, not a heading', () {
      expect(htmlOf('bonjour\n---\nhello'), 'bonjour<br/>---<br/>hello');
    });

    test('of equals stays text, not a heading', () {
      expect(htmlOf('bonjour\n===\nhello'), 'bonjour<br/>===<br/>hello');
    });

    test('keeps the other marks of the message', () {
      expect(htmlOf('**bonjour**\n---'), '<strong>bonjour</strong><br/>---');
    });

    test('after a blank line is still a divider', () {
      expect(htmlOf('bonjour\n\n---'), 'bonjour<hr />');
    });

    test('inside a code block is kept as written', () {
      expect(
        htmlOf('```\nbonjour\n---\n```'),
        '<pre><code>bonjour\n---\n</code></pre>',
      );
    });
  });

  group('a line under a quote', () {
    test('ends the quote', () {
      expect(
        htmlOf('> cite\nsuite'),
        '<blockquote><p>cite</p></blockquote><p>suite</p>',
      );
    });

    test('starting with > stays in the quote', () {
      expect(
        htmlOf('> cite\n> suite'),
        '<blockquote><p>cite<br/>suite</p></blockquote>',
      );
    });
  });

  group('other markdown is unchanged', () {
    test('bold, italic and strike', () {
      expect(
        htmlOf('**gras** *italique* ~~barré~~'),
        '<strong>gras</strong> <em>italique</em> <del>barré</del>',
      );
    });

    test('a list', () {
      expect(htmlOf('- un\n- deux'), '<ul><li>un</li><li>deux</li></ul>');
    });

    test('a numbered list', () {
      expect(htmlOf('1. un\n2. deux'), '<ol><li>un</li><li>deux</li></ol>');
    });

    test('inline code and a code block', () {
      expect(htmlOf('a `b` c'), 'a <code>b</code> c');
      expect(
        htmlOf('```\nlet a = 1;\n```'),
        '<pre><code>let a = 1;\n</code></pre>',
      );
    });

    test('a link', () {
      expect(
        htmlOf('[site](https://example.org)'),
        '<a href="https://example.org">site</a>',
      );
    });

    test('a heading written with #', () {
      expect(htmlOf('# titre'), '<h1>titre</h1>');
    });

    test('a user pill', () {
      expect(
        htmlOf('hi @alice:example.org'),
        'hi <a href="https://matrix.to/#/@alice:example.org">'
        '@alice:example.org</a>',
      );
    });

    test('plain lines', () {
      expect(htmlOf('bonjour\nhello'), 'bonjour<br/>hello');
    });
  });
  group('sendMarkdownTextEvent', () {
    late _SendingRoom sending;

    setUp(() async {
      sending = _SendingRoom(await getClient());
    });

    test('sends the line by line markdown of a text', () async {
      await sending.sendMarkdownTextEvent('bonjour\n---\nhello');

      expect(sending.sent.single, {
        'msgtype': MessageTypes.Text,
        'body': 'bonjour\n---\nhello',
        'format': 'org.matrix.custom.html',
        'formatted_body': 'bonjour<br/>---<br/>hello',
      });
    });

    test('lists the mentioned users', () async {
      await sending.sendMarkdownTextEvent('hi @alice:example.org');

      expect(sending.sent.single['m.mentions'], {
        'user_ids': ['@alice:example.org'],
      });
    });
  });
}

class _SendingRoom extends Room {
  _SendingRoom(Client client)
    : super(
        client: client,
        id: '!send:example.com',
        membership: Membership.join,
      );

  final sent = <Map<String, dynamic>>[];

  @override
  Future<String?> sendEvent(
    Map<String, dynamic> content, {
    String type = EventTypes.Message,
    String? txid,
    Event? inReplyTo,
    String? editEventId,
    String? threadRootEventId,
    String? threadLastEventId,
    bool displayPendingEvent = true,
  }) async {
    sent.add(content);
    return r'$sent';
  }
}
