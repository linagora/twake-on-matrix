import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_text_content_extension.dart';

import '../../../fake_client.dart';
import '../../usecase/room/send_text_message_interactor_test.mocks.dart';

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

    test('inside a longer fence is kept as written', () {
      expect(
        htmlOf('````\n```\nalpha\n---\n````'),
        '<pre><code>```\nalpha\n---\n</code></pre>',
      );
    });

    test('inside a quote stays text, not a heading', () {
      expect(
        htmlOf('> bonjour\n> ---'),
        '<blockquote><p>bonjour<br/>---</p></blockquote>',
      );
    });

    test('inside a code block in a quote is kept as written', () {
      expect(
        htmlOf('> ```\n> a\n> ---\n> ```'),
        '<blockquote><pre><code>a\n---\n</code></pre></blockquote>',
      );
    });

    test('inside a fence with an info string is kept as written', () {
      expect(
        htmlOf('```dart\nbonjour\n---\n```'),
        '<pre><code class="language-dart">bonjour\n---\n</code></pre>',
      );
    });

    test('inside a tilde fence is kept as written', () {
      expect(
        htmlOf('~~~\nbonjour\n---\n~~~'),
        '<pre><code>bonjour\n---\n</code></pre>',
      );
    });

    test('after a quoted fence closed by an unquoted line stays text', () {
      expect(
        htmlOf('> ```\n> a\nbonjour\n---'),
        '<blockquote><pre><code>a\n</code></pre></blockquote>'
        '<p>bonjour<br/>---</p>',
      );
    });

    test('under a list item and its continuation is still a divider', () {
      expect(htmlOf('- item\n  more\n---'), '<ul><li>itemmore</li></ul><hr />');
    });

    test('indented under a list item stays text in the item', () {
      expect(htmlOf('- item\n  ---'), '<ul><li>item---</li></ul>');
    });

    test('after a quote marker and a tab stays text, not a heading', () {
      expect(
        htmlOf('>\tbonjour\n>\t---'),
        '<blockquote><p>bonjour<br/>---</p></blockquote>',
      );
    });

    test('with Windows line endings stays text, not a heading', () {
      expect(htmlOf('bonjour\r\n---\r\nhello'), 'bonjour<br/>---<br/>hello');
    });

    test('inside a fence of a list item is kept as written', () {
      expect(
        htmlOf('- ~~~\n  alpha\n  ---\n  ~~~'),
        '<ul><li><pre><code>alpha\n---\n</code></pre></li></ul>',
      );
      expect(
        htmlOf('- ```\n  > literal\n  alpha\n  ---\n  ```'),
        '<ul><li><pre><code>&gt; literal\nalpha\n---\n</code></pre></li></ul>',
      );
    });

    test('under a paragraph of a list item after a blank line stays text', () {
      expect(
        htmlOf('10. item\n\n    bonjour\n    ---'),
        '<ol start="10"><li><p>item</p><p>bonjour<br/>---</p></li></ol>',
      );
    });

    test('after a line of inline code stays text, not a heading', () {
      expect(
        htmlOf('```code```\nbonjour\n---'),
        '<code>code</code><br/>bonjour<br/>---',
      );
    });

    test('under a # heading is still a divider', () {
      expect(htmlOf('# title\n---'), '<h1>title</h1><hr />');
    });

    test('under an indented code line is still a divider', () {
      expect(htmlOf('    code\n---'), '<pre><code>code\n</code></pre><hr />');
    });

    test('under an empty list item is still a divider', () {
      expect(htmlOf('-\n---'), '<ul><li></li></ul><hr />');
    });

    test('inside a maths block is kept as written', () {
      expect(
        htmlOf('\$\$\na\n---\nb\n===\n\$\$\nbonjour\n---'),
        '<div data-mx-maths="a---b==="><pre><code>a\n---\nb\n===</code></pre></div><p>bonjour<br/>---</p>',
      );
      expect(
        htmlOf('\$\$x\$\$\nbonjour\n---'),
        '<div data-mx-maths="x"><pre><code>x</code></pre></div><p>bonjour<br/>---</p>',
      );
    });

    test('under a one-line maths block is still a divider', () {
      expect(
        htmlOf('\$\$x\$\$\n---'),
        '<div data-mx-maths="x"><pre><code>x</code></pre></div><hr />',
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
    late MockRoom sending;

    setUp(() {
      sending = MockRoom();
      when(sending.client).thenReturn(MockClient());
      when(
        sending.sendEvent(
          any,
          txid: anyNamed('txid'),
          inReplyTo: anyNamed('inReplyTo'),
          editEventId: anyNamed('editEventId'),
          threadRootEventId: anyNamed('threadRootEventId'),
          threadLastEventId: anyNamed('threadLastEventId'),
        ),
      ).thenAnswer((_) async => r'$sent');
    });

    Map<String, dynamic> sentContent() =>
        verify(sending.sendEvent(captureAny)).captured.single
            as Map<String, dynamic>;

    test('sends the line by line markdown of a text', () async {
      await sending.sendMarkdownTextEvent('bonjour\n---\nhello');

      expect(sentContent(), {
        'msgtype': MessageTypes.Text,
        'body': 'bonjour\n---\nhello',
        'format': 'org.matrix.custom.html',
        'formatted_body': 'bonjour<br/>---<br/>hello',
      });
    });

    test('lists the mentioned users', () async {
      await sending.sendMarkdownTextEvent('hi @alice:example.org');

      expect(sentContent()['m.mentions'], {
        'user_ids': ['@alice:example.org'],
      });
    });
  });
}
