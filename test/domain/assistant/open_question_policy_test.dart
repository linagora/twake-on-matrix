import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/assistant/entities/assistant_question.dart';
import 'package:twake_chat/domain/assistant/policy/open_question_policy.dart';

void main() {
  const me = '@me:example.com';
  const assistant = '@assistant:example.com';
  const creator = '@creator:example.com';
  const stranger = '@stranger:example.com';
  final now = DateTime.utc(2026, 12, 8, 12);
  const hour = Duration(hours: 1);

  QuestionMessage message(
    String id, {
    String sender = assistant,
    Duration age = hour,
    bool isSent = true,
    bool isInThread = false,
    QuestionMark mark = const QuestionMark.none(),
  }) => QuestionMessage(
    eventId: id,
    senderId: sender,
    sentAt: now.subtract(age),
    isSent: isSent,
    isInThread: isInThread,
    mark: mark,
  );

  QuestionMessage question(
    String id, {
    String sender = assistant,
    Duration age = hour,
    bool isInThread = false,
    DateTime? expiresAt,
  }) => message(
    id,
    sender: sender,
    age: age,
    isInThread: isInThread,
    mark: QuestionMark.asked(
      id: 'q-$id',
      expiresAt: expiresAt ?? now.add(hour),
    ),
  );

  OpenQuestion? find(
    List<QuestionMessage> newestFirst, {
    Set<String> askers = const {assistant},
    DateTime? at,
  }) => const OpenQuestionPolicy().find(
    newestFirst: newestFirst,
    ownUserId: me,
    askerIds: askers,
    now: at ?? now,
  );

  test('opens the newest question of an asker', () {
    expect(
      find([question('new'), question('old')]),
      OpenQuestion(
        eventId: 'new',
        questionId: 'q-new',
        closesAt: now.add(hour),
      ),
    );
  });

  test('ignores the marked message of anybody else', () {
    final foreign = question('foreign', sender: stranger);

    expect(find([foreign]), isNull);
    expect(find([foreign, question('mine')])?.eventId, 'mine');
  });

  test('takes the questions of a second asker', () {
    expect(
      find(
        [question('c', sender: creator), question('a')],
        askers: {assistant, creator},
      )?.eventId,
      'c',
    );
  });

  test('keeps the question under a plain message of the asker', () {
    expect(find([message('plain'), question('q')])?.eventId, 'q');
  });

  test('closes past a newer message of the asker it cannot read', () {
    final unreadable = message('x', mark: const QuestionMark.unreadable());

    expect(find([unreadable, question('q')]), isNull);
  });

  test('closes once the user wrote after the question', () {
    expect(find([message('reply', sender: me), question('q')]), isNull);
  });

  test('closes once the user replied in a thread', () {
    final reply = message('reply', sender: me, isInThread: true);

    expect(find([reply, question('q')]), isNull);
  });

  test('stays open past a message of the user that has not gone out', () {
    final pending = message('pending', sender: me, isSent: false);

    expect(find([pending, question('q')])?.eventId, 'q');
  });

  test('ignores what the asker writes in a thread', () {
    final inThread = question('thread', isInThread: true);

    expect(find([inThread]), isNull);
    expect(find([inThread, question('q')])?.eventId, 'q');
  });

  test('closes at expires_ts and does not fall back to an older one', () {
    final expired = question('expired', expiresAt: now);

    expect(find([expired, question('older')]), isNull);
  });

  test('closes 24 h after the message whatever the mark says', () {
    final lasting = question(
      'q',
      age: const Duration(hours: 23),
      expiresAt: now.add(const Duration(days: 9)),
    );

    expect(find([lasting])?.closesAt, now.add(hour));
    expect(find([lasting], at: now.add(hour)), isNull);
  });
}
