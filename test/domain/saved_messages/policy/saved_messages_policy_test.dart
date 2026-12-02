import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/policy/saved_messages_policy.dart';

void main() {
  const policy = SavedMessagesPolicy();
  final now = DateTime.utc(2026, 11, 27, 12);

  SavedMessageRef saved(String eventId, int minutesAgo) => SavedMessageRef(
    roomId: '!room:example.org',
    eventId: eventId,
    savedAt: now.subtract(Duration(minutes: minutesAgo)),
  );

  List<SavedMessageRef> withSaved(
    List<SavedMessageRef> refs,
    String eventId, {
    required bool isSaved,
  }) => policy.withSaved(
    refs,
    SavedMessageRef(
      roomId: '!room:example.org',
      eventId: eventId,
      savedAt: now,
    ),
    isSaved: isSaved,
  );

  test('saving puts the message first, saved now', () {
    final refs = withSaved([saved('a', 5)], 'b', isSaved: true);

    expect(refs, [
      SavedMessageRef(roomId: '!room:example.org', eventId: 'b', savedAt: now),
      saved('a', 5),
    ]);
  });

  test('unsaving removes only that message', () {
    final refs = withSaved(
      [saved('a', 1), saved('b', 2), saved('c', 3)],
      'b',
      isSaved: false,
    );

    expect(refs, [saved('a', 1), saved('c', 3)]);
  });

  test('saving a saved message keeps one entry, moved first', () {
    final refs = withSaved([saved('a', 1), saved('b', 2)], 'b', isSaved: true);

    expect(refs.map((ref) => ref.eventId), ['b', 'a']);
    expect(refs.first.savedAt, now);
  });

  test('the same event id in another room is another message', () {
    final other = SavedMessageRef(
      roomId: '!other:example.org',
      eventId: 'a',
      savedAt: now,
    );

    final refs = withSaved([other], 'a', isSaved: false);

    expect(refs, [other]);
  });

  test(
    'keeps the ${SavedMessagesPolicy.maxSaved} newest, the oldest dropped',
    () {
      final full = [
        for (var i = 0; i < SavedMessagesPolicy.maxSaved; i++)
          saved('m$i', i + 1),
      ];

      final refs = withSaved(full, 'new', isSaved: true);

      expect(refs, hasLength(SavedMessagesPolicy.maxSaved));
      expect(refs.first.eventId, 'new');
      expect(refs.last.eventId, 'm${SavedMessagesPolicy.maxSaved - 2}');
    },
  );

  test('unsaving a message that is not saved changes nothing', () {
    final refs = withSaved([saved('a', 1)], 'b', isSaved: false);

    expect(refs, [saved('a', 1)]);
  });
}
