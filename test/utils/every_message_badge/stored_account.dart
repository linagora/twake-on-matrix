import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/twake_client.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';

import '../../data/datasource_impl/thread/thread_account.dart';
import 'server_push_rules.dart';

const bob = '@bob:example.org';
const _prefsType = 'app.twake.chat.room_notification_prefs';

/// The notification level of a room, by the push rule that carries it.
enum RoomLevel { all, mentionsOnly, nothing }

/// The options of a room, by their key on the wire.
enum RoomOption {
  badgeEveryMessage('badge_every_message'),
  followEveryThread('follow_all_threads');

  const RoomOption(this.key);

  final String key;
}

/// An account on the real database of the SDK, in memory: what a sync brings
/// is stored as in the app.
class StoredAccount extends TwakeClient {
  StoredAccount._(this._storage, DatabaseApi database, this.server)
    : super('stored-account-test', database: database, httpClient: server) {
    homeserver = Uri.parse('https://example.org');
    accessToken = 'token';
    backgroundSync = false;
  }

  static Future<StoredAccount> open() async {
    sqfliteFfiInit();
    return _on(
      await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      ),
    );
  }

  static Future<StoredAccount> _on(Database storage) async => StoredAccount._(
    storage,
    await MatrixSdkDatabase.init(
      'stored-account-test',
      database: storage,
      sqfliteFactory: databaseFactoryFfi,
    ),
    RecordingHomeserver(),
  );

  /// What stays on the device when the app closes.
  final Database _storage;

  final RecordingHomeserver server;

  /// The app opens again on the same device; the server has nothing new.
  Future<StoredAccount> reopen() async {
    final account = await _on(_storage);
    account.server.answer(const ServerRoute.get('sync'), {'next_batch': 's'});
    await account.init(
      newToken: 'token',
      newHomeserver: Uri.parse('https://example.org'),
      newUserID: threadOwner,
      newDeviceID: 'DEVICE',
      waitForFirstSync: false,
    );
    await account.counted();
    return account;
  }

  @override
  String? get userID => threadOwner;

  Room get team => getRoomById(teamRoomId)!;

  /// As the sync loop of the SDK: stored in one transaction, whose writes land
  /// after `onSync` was told. The counts that follow have run.
  Future<void> receive(Map<String, Object?> sync) async {
    await database.transaction(() async {
      await handleSync(SyncUpdate.fromJson({'next_batch': 's', ...sync}));
      await pumpEventQueue();
    });
    await counted();
  }

  Future<void> counted() async {
    await pumpEventQueue();
    await database.transaction(() async {});
    await pumpEventQueue();
  }

  /// The team room receives [events]; the server counts [notified] of them.
  Future<void> receiveInTeam(
    List<Map<String, Object?>> events, {
    int notified = 0,
    int highlighted = 0,
    bool afterGap = false,
  }) => receive({
    'rooms': {
      'join': {
        teamRoomId: {
          'timeline': {'events': events, 'limited': afterGap},
          'unread_notifications': {
            'notification_count': notified,
            'highlight_count': highlighted,
          },
        },
      },
    },
  });

  Future<void> receiveMembers(
    Map<String, String> displayNames, {
    int? joined,
  }) => receive({
    'rooms': {
      'join': {
        teamRoomId: {
          'summary': {'m.joined_member_count': joined ?? displayNames.length},
          'state': {
            'events': [
              for (final MapEntry(key: userId, value: name)
                  in displayNames.entries)
                {
                  ...message('\$member-$userId', type: EventTypes.RoomMember),
                  'sender': userId,
                  'state_key': userId,
                  'content': {'membership': 'join', 'displayname': name},
                },
            ],
          },
        },
      },
    },
  });

  Future<void> decrypt(Map<String, Object?> event) async {
    await database.transaction(
      () => database.storeEventUpdate(
        teamRoomId,
        Event.fromMatrixEvent(
          MatrixEvent.fromJson({...event, 'room_id': teamRoomId}),
          team,
        ),
        EventUpdateType.timeline,
        this,
      ),
    );
    await receiveInTeam([]);
  }

  /// The receipt another client of the user sent on [eventId].
  Future<void> receiveRead(String eventId, {String? threadId = 'main'}) =>
      receive({
        'rooms': {
          'join': {
            teamRoomId: {
              'ephemeral': {
                'events': [
                  {
                    'type': 'm.receipt',
                    'content': {
                      eventId: {
                        'm.read': {
                          threadOwner: {'ts': 1, 'thread_id': ?threadId},
                        },
                      },
                    },
                  },
                ],
              },
            },
          },
        },
      });

  Future<void> receiveAccountData(String type, Map<String, Object?> content) =>
      receive({
        'account_data': {
          'events': [
            {'type': type, 'content': content},
          ],
        },
      });

  /// The option and a message of the team room, in the same sync.
  Future<void> receiveBadgeEveryMessageWith(Map<String, Object?> event) =>
      receive({
        'account_data': {
          'events': [
            {'type': _prefsType, 'content': _teamOption},
          ],
        },
        'rooms': {
          'join': {
            teamRoomId: {
              'timeline': {
                'events': [event],
              },
            },
          },
        },
      });

  static const _teamOption = {
    'rooms': {
      teamRoomId: {'badge_every_message': true},
    },
  };

  /// The web writes the option of the team room.
  Future<void> receiveBadgeEveryMessage(bool isOn) =>
      receiveAccountData(_prefsType, isOn ? _teamOption : {'rooms': {}});

  /// The web writes [options] as the ones of the team room.
  Future<void> receiveTeamOptions(Set<RoomOption> options) =>
      receiveAccountData(_prefsType, {
        'rooms': {
          teamRoomId: {for (final option in options) option.key: true},
        },
      });

  Future<void> receiveLevel(
    RoomLevel level, {
    bool pushesOff = false,
    List<Object?> underride = ServerPushRules.underride,
  }) => receiveAccountData('m.push_rules', {
    'global': {
      'override': [
        if (level == RoomLevel.nothing) _silentRule(teamRoomId),
        if (pushesOff) _silentRule('app.twake.chat.push_off.$teamRoomId'),
        ...ServerPushRules.override,
      ],
      'room': [if (level == RoomLevel.mentionsOnly) _silentRule(teamRoomId)],
      'underride': underride,
    },
  });

  static Map<String, Object?> _silentRule(String id) => {
    'rule_id': id,
    'default': false,
    'enabled': true,
    'conditions': [
      {'kind': 'event_match', 'key': 'room_id', 'pattern': teamRoomId},
    ],
    'actions': <Object?>[],
  };
}

/// What the chat list shows for the team room.
extension TeamBadge on StoredAccount {
  int get badge => team.unreadBadgeCount;
}

/// A message of the timeline, from [sender].
Map<String, Object?> message(
  String id, {
  String sender = bob,
  String type = EventTypes.Message,
  Map<String, Object?>? relatesTo,
}) => {
  'type': type,
  'event_id': id,
  'sender': sender,
  'origin_server_ts': 1765450800000,
  'content': {
    if (type == EventTypes.Message) ...{'msgtype': 'm.text', 'body': id},
    'm.relates_to': ?relatesTo,
  },
};

Map<String, Object?> reply(String id, {String root = r'$lunch'}) =>
    message(id, relatesTo: {'rel_type': 'm.thread', 'event_id': root});

Map<String, Object?> mentioning(Map<String, Object?> event) => {
  ...event,
  'content': {
    ...event['content']! as Map<String, Object?>,
    'm.mentions': {
      'user_ids': [threadOwner],
    },
  },
};

Map<String, Object?> redactionOf(String id) => {
  ...message('${id}_redaction', type: EventTypes.Redaction),
  'redacts': id,
  'content': {'redacts': id},
};
