import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/unread_mention/models/timeline_mention_entry_mapper.dart';
import 'package:twake_chat/domain/unread_mention/entities/timeline_mention_entry.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/push_off_rule_extension.dart';

import '../../../fake_client.dart';

void main() {
  const me = '@admin:fakeServer';
  const other = '@other:fakeServer';
  const mapper = TimelineMentionEntryMapper();
  late Room room;
  late PushruleEvaluator pushRules;

  setUpAll(() async {
    room = Room(
      client: await getClient(),
      id: '!mentions:fakeServer',
      membership: Membership.join,
    );
    pushRules = PushruleEvaluator.fromRuleset(
      PushRuleSet.fromJson({
        'content': [
          {
            'rule_id': 'admin',
            'default': false,
            'enabled': true,
            'pattern': 'admin',
            'actions': [
              'notify',
              {'set_tweak': 'highlight'},
            ],
          },
        ],
      }),
    );
  });

  Event message(
    String eventId,
    String body, {
    String sender = other,
    String? threadRootId,
  }) => Event(
    senderId: sender,
    type: EventTypes.Message,
    room: room,
    eventId: eventId,
    content: {
      'msgtype': MessageTypes.Text,
      'body': body,
      if (threadRootId != null)
        'm.relates_to': {
          'rel_type': RelationshipTypes.thread,
          'event_id': threadRootId,
        },
    },
    originServerTs: DateTime.utc(2026, 12, 3),
  );

  TimelineMentionEntry entryOf(Event event) =>
      mapper.toEntry(event, pushRules: pushRules, ownUserId: me);

  test('a message the push rules highlight mentions the user', () {
    expect(
      entryOf(message(r'$a', 'hello admin')),
      const TimelineMentionEntry(
        eventId: r'$a',
        mentionsUser: true,
        isThreadReply: false,
      ),
    );
  });

  test('a message the push rules do not highlight is no mention', () {
    expect(entryOf(message(r'$a', 'hello')).mentionsUser, isFalse);
  });

  test('an own highlighted message is no mention', () {
    expect(
      entryOf(message(r'$a', 'hello admin', sender: me)).mentionsUser,
      isFalse,
    );
  });

  test('an edit of a highlighted message is no second mention', () {
    final edit = Event(
      senderId: other,
      type: EventTypes.Message,
      room: room,
      eventId: r'$edit',
      content: {
        'msgtype': MessageTypes.Text,
        'body': '* hello admin',
        'm.new_content': {'msgtype': MessageTypes.Text, 'body': 'hello admin'},
        'm.relates_to': {'rel_type': RelationshipTypes.edit, 'event_id': r'$a'},
      },
      originServerTs: DateTime.utc(2026, 12, 3),
    );

    expect(pushRules.match(edit).highlight, isTrue);
    expect(entryOf(edit).mentionsUser, isFalse);
  });

  test('a thread reply is flagged as one', () {
    expect(
      entryOf(
        message(r'$a', 'hello admin', threadRootId: r'$root'),
      ).isThreadReply,
      isTrue,
    );
  });

  test('a mention stays one while mobile notifications are off', () async {
    final client = await getClient();
    await client.handleSync(
      SyncUpdate(
        nextBatch: 'push-off',
        accountData: [
          BasicEvent(
            type: EventTypes.PushRules,
            content: {
              'global': {
                'override': [
                  {
                    'rule_id': pushOffRuleId(room.id),
                    'default': false,
                    'enabled': true,
                    'actions': <Object?>[],
                    'conditions': [
                      {
                        'kind': 'event_match',
                        'key': 'room_id',
                        'pattern': room.id,
                      },
                    ],
                  },
                ],
                'content': [
                  {
                    'rule_id': 'admin',
                    'default': false,
                    'enabled': true,
                    'pattern': 'admin',
                    'actions': [
                      'notify',
                      {'set_tweak': 'highlight'},
                    ],
                  },
                ],
              },
            },
          ),
        ],
      ),
    );

    final entries = mapper.toEntries([
      message(r'$a', 'hello admin'),
    ], client: client);

    expect(entries.single.mentionsUser, isTrue);
  });
}
