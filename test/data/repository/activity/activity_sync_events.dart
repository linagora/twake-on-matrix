import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/datasource_impl/activity/activity_datasource.provider.dart';
import 'package:twake_chat/data/datasource_impl/activity/activity_datasource_impl.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.provider.dart';

import '../../datasource_impl/thread/thread_account.dart';

/// The events the specs of the Activity give the sync, as the server sends
/// them (JSON of the spec), on one test day: 12 November 2026, UTC.

/// `9.utc`: 9 o'clock on the test day.
extension TestDayHour on int {
  DateTime get utc => DateTime.utc(2026, 11, 12, this);
}

/// `(9, 20).utc`: 9:20 on the test day.
extension TestDayTime on (int, int) {
  DateTime get utc => DateTime.utc(2026, 11, 12, $1, $2);
}

/// A message: its event id, who sent it, what it says and when.
typedef Said = ({String id, String sender, String body, DateTime at});

/// A reaction: its event id, who reacted, to which event, with which key,
/// and when.
typedef Reacted = ({
  String id,
  String sender,
  String target,
  String key,
  DateTime at,
});

/// A member of the room and the name it shows.
typedef Person = ({String id, String name});

Map<String, Object?> messageEvent(Said said) => {
  'type': EventTypes.Message,
  'event_id': said.id,
  'sender': said.sender,
  'origin_server_ts': said.at.millisecondsSinceEpoch,
  'content': {'msgtype': 'm.text', 'body': said.body},
};

/// [said] as a reply in [thread].
Map<String, Object?> threadReplyEvent(Said said, ThreadRef thread) => {
  ...messageEvent(said),
  'content': {
    'msgtype': 'm.text',
    'body': said.body,
    'm.relates_to': {
      'rel_type': RelationshipTypes.thread,
      'event_id': thread.rootEventId,
      'is_falling_back': true,
      'm.in_reply_to': {'event_id': thread.rootEventId},
    },
  },
};

Map<String, Object?> callNotificationEvent({
  required String id,
  required String sender,
  required DateTime at,
  bool ring = false,
  List<String> mentioned = const [],
}) => {
  'type': RtcNotificationContent.eventType,
  'event_id': id,
  'sender': sender,
  'origin_server_ts': at.millisecondsSinceEpoch,
  'content': {
    'notification_type': ring ? 'ring' : 'notification',
    'sender_ts': at.millisecondsSinceEpoch,
    'lifetime': 30000,
    'm.mentions': {'user_ids': mentioned},
  },
};

Map<String, Object?> videoEvent(Said said) => {
  ...messageEvent(said),
  'content': {
    'msgtype': MessageTypes.Video,
    'url': 'mxc://example.org/clip',
    'info': {'mimetype': 'video/mp4'},
  },
};

Map<String, Object?> reactionEvent(Reacted reacted) => {
  'type': EventTypes.Reaction,
  'event_id': reacted.id,
  'sender': reacted.sender,
  'origin_server_ts': reacted.at.millisecondsSinceEpoch,
  'content': {
    'm.relates_to': {
      'rel_type': RelationshipTypes.reaction,
      'event_id': reacted.target,
      'key': reacted.key,
    },
  },
};

/// [person] joined, with the name it shows.
Map<String, Object?> memberEvent(Person person) => {
  'type': EventTypes.RoomMember,
  'state_key': person.id,
  'sender': person.id,
  'event_id': '\$member${person.id}',
  'origin_server_ts': 8.utc.millisecondsSinceEpoch,
  'content': {'membership': 'join', 'displayname': person.name},
};

/// The team room is named « Team ».
final Map<String, Object?> teamNameEvent = {
  'type': EventTypes.RoomName,
  'state_key': '',
  'sender': threadOwner,
  'event_id': r'$nameTeam',
  'origin_server_ts': 8.utc.millisecondsSinceEpoch,
  'content': {'name': 'Team'},
};

/// The Activity reads the lists again after 50 ms instead of 1 s, for the
/// specs that do not check the rate.
final Override fastActivityRate = activityDatasourceProvider.overrideWith((
  ref,
) {
  final client = ref.watch(activeMatrixClientProvider);
  final datasource = ActivityDatasourceImpl(
    client,
    threadUnread: ref.watch(threadUnreadStoreProvider(client)),
    changesRate: const Duration(milliseconds: 50),
  );
  ref.onDispose(datasource.dispose);
  return datasource;
});

/// Lets the lookups, the root reads and the streams run: returns once
/// [seen] got nothing new for 300 ms, longer than the rate limit of
/// [fastActivityRate] (8 s at most).
Future<void> settle(List<Object?> seen) async {
  final deadline = DateTime.now().add(const Duration(seconds: 8));
  var count = -1;
  var quiet = 0;
  while (quiet < 15 && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    quiet = seen.length == count ? quiet + 1 : 0;
    count = seen.length;
  }
}

/// The same instant, whatever the time zone the SDK gives the date in.
Matcher sameInstant(DateTime expected) => predicate<DateTime>(
  (actual) => actual.isAtSameMomentAs(expected),
  'the instant $expected',
);
