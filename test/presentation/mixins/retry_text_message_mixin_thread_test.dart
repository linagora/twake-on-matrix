import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/presentation/mixins/retry_text_message_mixin.dart';

import '../../domain/usecase/room/send_text_message_interactor_test.mocks.dart';

class _Retrier with RetryTextMessageMixin {}

const _rootId = r'$root';
const _lastId = r'$last';
const _quotedId = r'$quoted';
const _txid = 'txid-1';

/// The room and the retrier of one test, and what the tests do with them.
class _Case {
  late MockRoom room;
  late _Retrier retrier;

  void reset() {
    room = MockRoom();
    when(room.id).thenReturn('!room:example.org');
    when(
      room.sendTextEvent(
        any,
        txid: anyNamed('txid'),
        inReplyTo: anyNamed('inReplyTo'),
        editEventId: anyNamed('editEventId'),
        parseCommands: anyNamed('parseCommands'),
        threadRootEventId: anyNamed('threadRootEventId'),
        threadLastEventId: anyNamed('threadLastEventId'),
      ),
    ).thenAnswer((_) async => r'$sent');
    retrier = _Retrier();
  }

  Event failed(Map<String, Object?>? relatesTo, {String body = 'hello'}) =>
      Event(
        type: EventTypes.Message,
        content: {
          'msgtype': MessageTypes.Text,
          'body': body,
          'm.relates_to': ?relatesTo,
        },
        eventId: r'$local',
        senderId: '@alice:example.org',
        originServerTs: DateTime.utc(2026, 11, 15),
        room: room,
        status: EventStatus.error,
        unsigned: {'transaction_id': _txid},
      );

  /// A thread reply: [quote] false is the fallback to the last event.
  Map<String, Object?> threadReply({required bool quote}) => {
    'rel_type': RelationshipTypes.thread,
    'event_id': _rootId,
    'is_falling_back': !quote,
    'm.in_reply_to': {'event_id': quote ? _quotedId : _lastId},
  };

  Future<void> verifySentOnce({
    Event? inReplyTo,
    String? threadRootEventId,
    String? threadLastEventId,
    String text = 'hello',
  }) async {
    verify(
      room.sendTextEvent(
        text,
        txid: _txid,
        inReplyTo: inReplyTo,
        editEventId: null,
        parseCommands: false,
        threadRootEventId: threadRootEventId,
        threadLastEventId: threadLastEventId,
      ),
    ).called(1);
  }

  /// The message the room finds again for the quote, on two lines.
  Event quotedMessage({String body = 'line one\nline two'}) {
    final quoted = Event(
      type: EventTypes.Message,
      content: {'msgtype': MessageTypes.Text, 'body': body},
      eventId: _quotedId,
      senderId: '@bob:example.org',
      originServerTs: DateTime.utc(2026, 11, 15),
      room: room,
    );
    when(room.getEventById(_quotedId)).thenAnswer((_) async => quoted);
    return quoted;
  }
}

/// The body the SDK writes for a reply (matrix 13.0.0, `Room.sendEvent`): each
/// line of the quote behind "> ", a blank line, then the text.
const _fallback = '> <@bob:example.org> line one\n> line two\n\n';

void _defineFallbackTests(_Case c) {
  group('the reply fallback stored in the body of a failed quote', () {
    test('is not sent again with a quote in a thread', () async {
      final quoted = c.quotedMessage();
      final event = c.failed(
        c.threadReply(quote: true),
        body: '${_fallback}hello',
      );

      await c.retrier.retryTextMessage(event);

      await c.verifySentOnce(
        inReplyTo: quoted,
        threadRootEventId: _rootId,
        threadLastEventId: _quotedId,
      );
    });

    test('is not sent again with a quote in the main room', () async {
      final quoted = c.quotedMessage();
      final event = c.failed({
        'm.in_reply_to': {'event_id': _quotedId},
      }, body: '${_fallback}hello');

      await c.retrier.retryTextMessage(event);

      await c.verifySentOnce(inReplyTo: quoted);
    });
  });
}

/// The stored text was parsed when it was first sent: a retry sends it as
/// text, even when it starts with a slash.
void _defineSlashTextTests(_Case c) {
  group('a failed text that starts with a slash', () {
    const path = '/etc/hosts';

    test('is resent as text, not run as a command', () async {
      await c.retrier.retryTextMessage(c.failed(null, body: path));

      await c.verifySentOnce(text: path);
    });

    test('is resent as text when it quotes a message in a thread', () async {
      final quoted = c.quotedMessage();
      final event = c.failed(
        c.threadReply(quote: true),
        body: '$_fallback$path',
      );

      await c.retrier.retryTextMessage(event);

      await c.verifySentOnce(
        text: path,
        inReplyTo: quoted,
        threadRootEventId: _rootId,
        threadLastEventId: _quotedId,
      );
    });

    test('is resent as text when it quotes a message in the room', () async {
      final quoted = c.quotedMessage();
      final event = c.failed({
        'm.in_reply_to': {'event_id': _quotedId},
      }, body: '$_fallback$path');

      await c.retrier.retryTextMessage(event);

      await c.verifySentOnce(text: path, inReplyTo: quoted);
    });
  });
}

void _defineOwnQuoteLineTests(_Case c) {
  group('a text that starts with a quote line but quotes nothing', () {
    const own = '> a quoted line\nmy text';

    test('is resent unchanged', () async {
      await c.retrier.retryTextMessage(c.failed(null, body: own));

      await c.verifySentOnce(text: own);
    });

    test('is resent unchanged as a thread reply', () async {
      final event = c.failed(c.threadReply(quote: false), body: own);

      await c.retrier.retryTextMessage(event);

      await c.verifySentOnce(
        text: own,
        threadRootEventId: _rootId,
        threadLastEventId: _lastId,
      );
    });
  });
}

/// Retrying a failed text must resend it with the same relation: a failed
/// thread reply goes back to its thread (root + last event, no quote), a
/// failed classic reply reloads its quote.
void main() {
  final c = _Case();

  setUp(c.reset);

  test(
    'a failed thread reply is resent to its thread, without a quote',
    () async {
      await c.retrier.retryTextMessage(c.failed(c.threadReply(quote: false)));

      await c.verifySentOnce(
        threadRootEventId: _rootId,
        threadLastEventId: _lastId,
      );
      verifyNever(c.room.getEventById(any));
    },
  );

  test(
    'a failed classic reply reloads its quote and is not threaded',
    () async {
      final quoted = c.quotedMessage(body: 'original');
      final event = c.failed({
        'm.in_reply_to': {'event_id': _quotedId},
      });

      await c.retrier.retryTextMessage(event);

      await c.verifySentOnce(inReplyTo: quoted);
      verify(c.room.getEventById(_quotedId)).called(1);
    },
  );

  test('a failed thread reply that quotes a message is resent with its quote '
      'and its thread root', () async {
    final quoted = c.quotedMessage(body: 'original');

    await c.retrier.retryTextMessage(c.failed(c.threadReply(quote: true)));

    verify(
      c.room.sendTextEvent(
        'hello',
        txid: _txid,
        inReplyTo: quoted,
        editEventId: null,
        parseCommands: false,
        threadRootEventId: _rootId,
        threadLastEventId: anyNamed('threadLastEventId'),
      ),
    ).called(1);
  });

  test('a failed plain message is resent without any relation', () async {
    await c.retrier.retryTextMessage(c.failed(null));

    await c.verifySentOnce();
    verifyNever(c.room.getEventById(any));
  });

  _defineFallbackTests(c);
  _defineOwnQuoteLineTests(c);
  _defineSlashTextTests(c);
}
