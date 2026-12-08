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

const _fallback = '> <@bob:example.org> line one\n> line two\n\n';

Map<String, Object?> _threadReply({required bool quote}) => {
  'rel_type': RelationshipTypes.thread,
  'event_id': _rootId,
  'is_falling_back': !quote,
  'm.in_reply_to': {'event_id': quote ? _quotedId : _lastId},
};

const _classicReply = <String, Object?>{
  'm.in_reply_to': {'event_id': _quotedId},
};

final _failedTexts = <String, ({Map<String, Object?>? relatesTo, String body})>{
  'a plain message': (relatesTo: null, body: 'hello'),
  'a thread reply': (relatesTo: _threadReply(quote: false), body: 'hello'),
  'a thread reply with a quote': (
    relatesTo: _threadReply(quote: true),
    body: '${_fallback}hello',
  ),
  'a classic reply': (relatesTo: _classicReply, body: '${_fallback}hello'),
  'a text that starts with a slash': (relatesTo: null, body: '/etc/hosts'),
  'a text that starts with its own quote line': (
    relatesTo: null,
    body: '> a quoted line\nmy text',
  ),
};

void main() {
  for (final MapEntry(key: name, value: failed) in _failedTexts.entries) {
    test('$name is resent as stored, without running a command or rebuilding '
        'its relation', () async {
      final room = MockRoom();
      when(
        room.sendEvent(any, txid: anyNamed('txid')),
      ).thenAnswer((_) async => r'$sent');
      final content = <String, Object?>{
        'msgtype': MessageTypes.Text,
        'body': failed.body,
        'app.twake.chat.silent': true,
        'm.relates_to': ?failed.relatesTo,
      };

      await _Retrier().retryTextMessage(
        Event(
          type: EventTypes.Message,
          content: {...content},
          eventId: r'$local',
          senderId: '@alice:example.org',
          originServerTs: DateTime.utc(2026, 11, 15),
          room: room,
          status: EventStatus.error,
          unsigned: {'transaction_id': _txid},
        ),
      );

      verify(room.sendEvent(content, txid: _txid)).called(1);
      verifyNever(room.sendTextEvent(any));
      verifyNever(room.getEventById(any));
    });
  }

  test('a failed event without msgtype is resent under its own type', () async {
    const type = 'org.matrix.msc3381.poll.start';
    const content = <String, Object?>{'org.matrix.msc3381.poll.start': {}};
    final room = MockRoom();
    when(
      room.sendEvent(any, type: anyNamed('type'), txid: anyNamed('txid')),
    ).thenAnswer((_) async => r'$sent');

    await _Retrier().retryTextMessage(
      Event(
        type: type,
        content: {...content},
        eventId: _txid,
        senderId: '@alice:example.org',
        originServerTs: DateTime.utc(2026, 11, 15),
        room: room,
        status: EventStatus.error,
      ),
    );

    verify(room.sendEvent(content, type: type, txid: _txid)).called(1);
  });
}
