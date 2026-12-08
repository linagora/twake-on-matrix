import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:twake_chat/data/assistant/models/question_message_reader.dart';
import 'package:twake_chat/domain/assistant/entities/assistant_question.dart';

import '../../fake_client.dart';

void main() {
  const assistant = '@assistant:example.com';
  const key = 'app.twake.assistant.question';
  const reader = QuestionMessageReader();
  final sentAt = DateTime.utc(2026, 12, 8, 10);
  final expiresAt = DateTime.utc(2026, 12, 8, 11);
  final mark = {'id': 'q1', 'expires_ts': expiresAt.millisecondsSinceEpoch};
  final asked = QuestionMark.asked(id: 'q1', expiresAt: expiresAt);

  late Room room;

  setUp(() {
    room = Room(
      id: '!room:example.com',
      client: Client('assistant-reader', database: MockDatabase()),
    );
  });

  Event event(
    String id, {
    Map<String, Object?> content = const {'msgtype': 'm.text', 'body': 'Ok?'},
    String type = EventTypes.Message,
    EventStatus status = EventStatus.synced,
  }) => Event(
    room: room,
    eventId: id,
    senderId: assistant,
    type: type,
    status: status,
    originServerTs: sentAt,
    content: content,
  );

  Event marked(String id, Object? value) =>
      event(id, content: {'msgtype': 'm.text', 'body': 'Ok?', key: value});

  Timeline timelineOf(List<Event> events) {
    final timeline = Timeline(
      room: room,
      chunk: TimelineChunk(events: events),
    );
    addTearDown(timeline.cancelSubscriptions);
    return timeline;
  }

  QuestionMark markOf(Event source) =>
      reader.read(timelineOf([source])).single.mark;

  test('reads the mark of a message', () {
    expect(
      reader.read(timelineOf([marked('a', mark)])).single,
      QuestionMessage(
        eventId: 'a',
        senderId: assistant,
        sentAt: sentAt,
        isSent: true,
        isInThread: false,
        mark: asked,
      ),
    );
  });

  test('a message without the key asks nothing', () {
    expect(markOf(event('a')), const QuestionMark.none());
  });

  test('a mark that cannot be read is unreadable', () {
    for (final value in [
      null,
      'yes',
      <String, Object?>{},
      {'id': '', 'expires_ts': 1},
      {'id': 'q1'},
      {'id': 'q1', 'expires_ts': 'soon'},
      {'id': 'q1', 'expires_ts': double.nan},
      {'id': 7, 'expires_ts': 1},
    ]) {
      expect(
        markOf(marked('a', value)),
        const QuestionMark.unreadable(),
        reason: '$value',
      );
    }
  });

  test('takes an out of range expiry without failing', () {
    final read = markOf(marked('a', {'id': 'q1', 'expires_ts': 1e300}));

    expect(read, isA<AskedQuestionMark>());
  });

  test('an undecrypted message is unreadable, edit or not', () {
    final content = {'msgtype': MessageTypes.BadEncrypted};

    expect(
      markOf(event('a', type: EventTypes.Encrypted, content: content)),
      const QuestionMark.unreadable(),
    );
    expect(
      markOf(
        event(
          'b',
          type: EventTypes.Encrypted,
          content: {
            ...content,
            'm.relates_to': {'rel_type': 'm.replace', 'event_id': 'a'},
          },
        ),
      ),
      const QuestionMark.unreadable(),
    );
  });

  test('a deleted message is unreadable', () {
    final deleted = marked('a', mark)
      ..setRedactionEvent(
        event('r', type: EventTypes.Redaction, content: const {}),
      );

    expect(markOf(deleted), const QuestionMark.unreadable());
  });

  test('reads the mark of the last edit', () {
    Event edit(Map<String, Object?> newContent) => event(
      'edit',
      content: {
        'msgtype': 'm.text',
        'body': '* Ok?',
        'm.new_content': newContent,
        'm.relates_to': {'rel_type': 'm.replace', 'event_id': 'a'},
      },
    );
    final added = reader.read(
      timelineOf([
        edit({'msgtype': 'm.text', 'body': 'Ok?', key: mark}),
        event('a'),
      ]),
    );
    final removed = reader.read(
      timelineOf([
        edit({'msgtype': 'm.text', 'body': 'Never mind'}),
        marked('a', mark),
      ]),
    );

    expect(added.single.mark, asked);
    expect(removed.single.mark, const QuestionMark.none());
  });

  test('tells thread replies and messages not gone out apart', () {
    final reply = event(
      'a',
      content: {
        'msgtype': 'm.text',
        'body': 'yes',
        'm.relates_to': {'rel_type': 'm.thread', 'event_id': 'root'},
      },
    );
    final read = reader.read(
      timelineOf([
        reply,
        event('b', status: EventStatus.sending),
        event('c', status: EventStatus.error),
        event('d', status: EventStatus.sent),
      ]),
    );

    expect(read.map((m) => m.isInThread), [true, false, false, false]);
    expect(read.map((m) => m.isSent), [true, false, false, true]);
  });

  test('reads messages, stickers and polls but no reaction or state', () {
    final read = reader.read(
      timelineOf([
        event('reaction', type: EventTypes.Reaction, content: const {}),
        event('member', type: EventTypes.RoomMember, content: const {}),
        event('sticker', type: EventTypes.Sticker),
        event('poll', type: 'org.matrix.msc3381.poll.start'),
        event('text'),
      ]),
    );

    expect(read.map((m) => m.eventId), ['sticker', 'poll', 'text']);
  });

  test('reads nothing while the timeline misses the newest events', () {
    final timeline = timelineOf([marked('a', mark)])..allowNewEvent = false;

    expect(reader.read(timeline), isEmpty);
  });

  test('tells which message asks a question', () {
    final question = marked(r'$q', mark);
    final plain = event(r'$plain');
    final broken = marked(r'$broken', {'id': ''});
    final timeline = timelineOf([question, plain, broken]);

    expect(reader.marksQuestion(question, timeline), isTrue);
    expect(reader.marksQuestion(plain, timeline), isFalse);
    expect(reader.marksQuestion(broken, timeline), isFalse);
  });
}
