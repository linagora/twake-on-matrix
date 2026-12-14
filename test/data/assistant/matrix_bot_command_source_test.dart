import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/assistant/datasources_impl/matrix_bot_command_source.dart';
import 'package:twake_chat/data/assistant/datasources_impl/matrix_bot_command_source.provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

const _roomId = '!room:example.com';
const _bot = '@bot_alice:example.com';

class _Client extends Fake implements Client {
  _Client(this.userID);

  @override
  final String userID;

  Room? room;

  @override
  final CachedStreamController<({String roomId, StrippedStateEvent state})>
  onRoomState = CachedStreamController();

  @override
  Room? getRoomById(String id) => id == room?.id ? room : null;
}

class _Room extends Room {
  _Room(Client client) : super(id: _roomId, client: client);

  final Map<String, List<StrippedStateEvent>> stored = {};
  final Map<String, String> serverMembers = {};
  final asked = <String>[];
  Exception? loadFailure;

  @override
  Future<void> postLoad() async {
    if (loadFailure case final failure?) throw failure;
    for (final events in stored.values) {
      events.forEach(setState);
    }
  }

  @override
  Future<User?> requestUser(
    String mxID, {
    bool ignoreErrors = false,
    bool requestState = true,
    bool? requestProfile,
  }) async {
    asked.add(mxID);
    final membership = serverMembers[mxID];
    if (membership == null) return null;
    return User(mxID, membership: membership, room: this);
  }
}

StrippedStateEvent _commands(
  Object? commands, {
  String type = 'org.matrix.msc4332.commands',
  String bot = _bot,
}) => StrippedStateEvent(
  type: type,
  stateKey: bot,
  senderId: bot,
  content: {'commands': commands},
);

Map<String, Object?> _entry(String syntax, [String? description]) => {
  'syntax': syntax,
  if (description != null)
    'description': {
      'm.text': [
        {'body': description},
      ],
    },
};

void main() {
  late _Client client;
  late _Room room;

  setUp(() {
    client = _Client('@alice:example.com');
    room = _Room(client);
    client.room = room;
  });

  Future<Map<String, List<(String, String, String)>>> announced() async => {
    for (final MapEntry(:key, :value) in (await MatrixBotCommandSource(
      client,
    ).announcedIn(_roomId)).entries)
      key: [
        for (final command in value)
          if (command.botId == key)
            (command.name, command.syntax, command.description),
      ],
  };

  test(
    'reads the commands of both event types, loaded with the room',
    () async {
      room.stored['unstable'] = [
        _commands([_entry('gif {search}', 'Find a GIF')]),
      ];
      room.stored['stable'] = [
        _commands([
          _entry('gif {search}', 'Find a GIF'),
          _entry('status'),
        ], type: 'm.bot.commands'),
      ];

      expect(await announced(), {
        _bot: [('gif', 'gif {search}', 'Find a GIF'), ('status', 'status', '')],
      });
    },
  );

  test(
    'reads what is already loaded when the rest of the room cannot be',
    () async {
      room.setState(_commands([_entry('status')]));
      room.loadFailure = Exception('database closed');

      expect(await announced(), {
        _bot: [('status', 'status', '')],
      });
    },
  );

  test('skips what it cannot read', () async {
    room.setState(
      _commands([
        'status',
        null,
        {'syntax': 3},
        {'syntax': '   '},
        {'syntax': '/slash'},
        {'syntax': '{argument} first'},
        {'syntax': 'a', 'description': 'text'},
        {
          'syntax': 'b',
          'description': {'m.text': <Object?>[]},
        },
        {
          'syntax': 'c',
          'description': {
            'm.text': [
              {'body': 4},
            ],
          },
        },
      ]),
    );
    room.setState(_commands('status', bot: '@bot_bob:example.com'));

    expect(await announced(), {
      _bot: [('a', 'a', ''), ('b', 'b', ''), ('c', 'c', '')],
    });
  });

  test('reads only the commands sent with "!", the default', () async {
    for (final (sigil, isRead) in [('!', true), (null, true), ('?', false)]) {
      room.setState(
        StrippedStateEvent(
          type: 'org.matrix.msc4332.commands',
          stateKey: _bot,
          senderId: _bot,
          content: {
            'sigil': sigil,
            'commands': [_entry('status')],
          },
        ),
      );

      expect((await announced()).containsKey(_bot), isRead, reason: '$sigil');
    }
  });

  test('a room of another account is not read', () async {
    room.setState(_commands([_entry('status')]));

    expect(
      await MatrixBotCommandSource(
        _Client('@bob:example.com'),
      ).announcedIn(_roomId),
      isEmpty,
    );
  });

  test('a member loaded with the room is not asked to the server', () async {
    room.setState(User(_bot, membership: 'join', room: room));

    expect(await MatrixBotCommandSource(client).hasJoined(_roomId, _bot), true);
    expect(room.asked, isEmpty);
  });

  test('asks for a member not loaded yet', () async {
    room.serverMembers[_bot] = 'join';

    expect(await MatrixBotCommandSource(client).hasJoined(_roomId, _bot), true);
  });

  test('a bot that left or was never there has not joined', () async {
    final source = MatrixBotCommandSource(client);
    expect(await source.hasJoined(_roomId, _bot), false);

    room.setState(User(_bot, membership: 'leave', room: room));
    expect(await source.hasJoined(_roomId, _bot), false);

    room.setState(User(_bot, membership: 'invite', room: room));
    expect(await source.hasJoined(_roomId, _bot), false);
  });

  test('an id that is not a user id is never asked for', () async {
    expect(
      await MatrixBotCommandSource(client).hasJoined(_roomId, 'bot'),
      false,
    );
    expect(room.asked, isEmpty);
  });

  test('each account reads its own room', () async {
    final other = _Client('@bob:example.com');
    other.room = _Room(other)..setState(_commands([_entry('theirs')]));
    room.setState(_commands([_entry('mine')]));
    final container = ProviderContainer.test(
      overrides: [accountClientsProvider.overrideWithBuild((_, _) => [])],
    );
    final both = ProviderContainer.test(
      overrides: [
        accountClientsProvider.overrideWithBuild((_, _) => [client, other]),
      ],
    );

    Future<List<String>> namesFor(String userId) async => [
      for (final commands
          in (await both
                  .read(botCommandSourceProvider(userId))!
                  .announcedIn(_roomId))
              .values)
        for (final command in commands) command.name,
    ];

    expect(await namesFor('@alice:example.com'), ['mine']);
    expect(await namesFor('@bob:example.com'), ['theirs']);
    expect(
      container.read(botCommandSourceProvider('@alice:example.com')),
      isNull,
    );
  });
}
