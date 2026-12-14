import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/room_notifications/datasources_impl/mobile_notifications_datasource_impl.dart';
import 'package:twake_chat/domain/room_notifications/exceptions/mobile_notifications_exception.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/push_off_rule_extension.dart';

import '../../datasource_impl/thread/thread_account.dart';

const _rulePath =
    'pushrules/global/override/app.twake.chat.push_off.$teamRoomId';
const _writeRule = ServerRoute.put(_rulePath);
const _enableRule = ServerRoute.put('$_rulePath/enabled');
const _deleteRule = ServerRoute.delete(_rulePath);

Map<String, Object?> _pushOffRule({
  String roomId = teamRoomId,
  bool enabled = true,
}) => {
  'rule_id': 'app.twake.chat.push_off.$roomId',
  'default': false,
  'enabled': enabled,
  'actions': <Object?>[],
  'conditions': [
    {'kind': 'event_match', 'key': 'room_id', 'pattern': roomId},
    {'kind': 'event_match', 'key': 'type', 'pattern': 'm.room.*'},
  ],
};

Map<String, Object?> _mentionRule() => {
  'rule_id': '.m.rule.is_user_mention',
  'default': true,
  'enabled': true,
  'actions': [
    'notify',
    {'set_tweak': 'highlight'},
  ],
  'conditions': [
    {
      'kind': 'event_property_contains',
      'key': r'content.m\.mentions.user_ids',
      'value': threadOwner,
    },
  ],
};

const _ringRule = {
  'rule_id': 'app.twake.chat.call_ring',
  'default': false,
  'enabled': true,
  'actions': ['notify'],
  'conditions': [
    {
      'kind': 'event_match',
      'key': 'type',
      'pattern': 'org.matrix.msc4075.rtc.notification',
    },
  ],
};

late RecordingHomeserver _server;
late ThreadAccount _account;
late MobileNotificationsDatasourceImpl _datasource;

Future<void> _receiveRules(List<Object?> override) => _account.receiveSync({
  'account_data': {
    'events': [
      {
        'type': 'm.push_rules',
        'content': {
          'global': {
            'override': override,
            'underride': [_ringRule],
          },
        },
      },
    ],
  },
});

Future<bool> _read([String roomId = teamRoomId]) =>
    _datasource.watchMobileNotifications(roomId).first;

Future<void> _expectSaveFails(Future<void> save) =>
    expectLater(save, throwsA(isA<MobileNotificationsSaveFailedException>()));

Event _event(String type, {Map<String, Object?> content = const {}}) => Event(
  senderId: '@other:example.org',
  type: type,
  eventId: r'$event',
  originServerTs: DateTime.utc(2026, 12, 8),
  content: content,
  room: Room(id: teamRoomId, client: _account),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _server = RecordingHomeserver();
    _account = ThreadAccount(_server);
    await _account.start();
    _datasource = MobileNotificationsDatasourceImpl(_account);
  });

  group('reading', _readTests);
  group('turning off', _turnOffTests);
  group('turning on', _turnOnTests);
  group('inside the app', _inAppTests);
}

void _readTests() {
  test('is on without any push rule', () async {
    expect(await _read(), isTrue);
  });

  test('is off with the enabled rule of the room', () async {
    await _receiveRules([_pushOffRule()]);

    expect(await _read(), isFalse);
  });

  test('is on when another client disabled the rule', () async {
    await _receiveRules([_pushOffRule(enabled: false)]);

    expect(await _read(), isTrue);
  });

  test('is on when the rule is the one of another room', () async {
    await _receiveRules([_pushOffRule(roomId: '!other:example.org')]);

    expect(await _read(), isTrue);
  });

  test('is on when the push rules cannot be parsed', () async {
    await _receiveRules([
      {'rule_id': 42},
      'nonsense',
    ]);

    expect(await _read(), isTrue);
  });

  test('follows the changes of another device', () async {
    final values = <bool>[];
    final watching = _datasource
        .watchMobileNotifications(teamRoomId)
        .listen(values.add);
    await pumpEventQueue();

    await _receiveRules([_pushOffRule()]);
    await _account.receiveSync({
      'account_data': {
        'events': [
          {'type': 'm.direct', 'content': <String, Object?>{}},
        ],
      },
    });
    await _receiveRules([]);
    await pumpEventQueue();
    await watching.cancel();

    expect(values, [true, false, true]);
  });

  test('leaves the level of the room as it was', () async {
    final room = Room(id: teamRoomId, client: _account);

    await _receiveRules([_pushOffRule()]);

    expect(room.pushRuleState, PushRuleState.notify);
  });
}

void _turnOffTests() {
  test('writes the rule of the web, then enables it', () async {
    await _datasource.setMobileNotifications(teamRoomId, isEnabled: false);

    expect(_server.callsTo(_writeRule).first.body, {
      'actions': <Object?>[],
      'conditions': [
        {'kind': 'event_match', 'key': 'room_id', 'pattern': teamRoomId},
        {'kind': 'event_match', 'key': 'type', 'pattern': 'm.room.*'},
      ],
    });
    expect(_server.callsTo(_enableRule).single.body, {'enabled': true});
    expect(
      _server.calls.indexWhere((call) => call.path == _rulePath),
      lessThan(_server.calls.indexWhere((call) => call.hits(_enableRule))),
    );
  });

  test('writes no other rule, so the level stays', () async {
    await _datasource.setMobileNotifications(teamRoomId, isEnabled: false);

    expect(
      _server.calls
          .where((call) => call.path.startsWith('pushrules/'))
          .map((call) => call.path),
      [_rulePath, '$_rulePath/enabled'],
    );
  });

  test('fails when the server refuses the rule', () async {
    _server.fail(_writeRule, ServerError.forbidden);

    await _expectSaveFails(
      _datasource.setMobileNotifications(teamRoomId, isEnabled: false),
    );
  });

  test('fails when the rule cannot be enabled', () async {
    _server.fail(_enableRule);

    await _expectSaveFails(
      _datasource.setMobileNotifications(teamRoomId, isEnabled: false),
    );
  });

  test('fails when the answer of the server is lost', () async {
    _server.loseResponses(_writeRule);

    await _expectSaveFails(
      _datasource.setMobileNotifications(teamRoomId, isEnabled: false),
    );
  });

  test('fails without an account', () async {
    await _expectSaveFails(
      const MobileNotificationsDatasourceImpl(
        null,
      ).setMobileNotifications(teamRoomId, isEnabled: false),
    );
  });

  test('writes on the account it was made for only', () async {
    final otherServer = RecordingHomeserver();
    final otherAccount = ThreadAccount(otherServer);
    await otherAccount.start();

    await _datasource.setMobileNotifications(teamRoomId, isEnabled: false);

    expect(otherServer.callsTo(_writeRule), isEmpty);
    expect(_server.callsTo(_writeRule), isNotEmpty);
  });
}

void _turnOnTests() {
  test('deletes the rule', () async {
    await _datasource.setMobileNotifications(teamRoomId, isEnabled: false);

    await _datasource.setMobileNotifications(teamRoomId, isEnabled: true);

    expect(_server.callsTo(_deleteRule), hasLength(1));
  });

  test('succeeds when the rule is already gone', () async {
    _server.fail(_deleteRule, ServerError.notFound);

    await expectLater(
      _datasource.setMobileNotifications(teamRoomId, isEnabled: true),
      completes,
    );
  });

  test('fails when the server refuses to delete', () async {
    _server.fail(_deleteRule, ServerError.forbidden);

    await _expectSaveFails(
      _datasource.setMobileNotifications(teamRoomId, isEnabled: true),
    );
  });
}

void _inAppTests() {
  final mention = {
    'msgtype': MessageTypes.Text,
    'body': 'hello',
    'm.mentions': {
      'user_ids': [threadOwner],
    },
  };

  test('keeps a mention a mention', () async {
    await _receiveRules([_pushOffRule(), _mentionRule()]);
    final event = _event(EventTypes.Message, content: mention);

    expect(_account.pushruleEvaluator.match(event).highlight, isFalse);
    expect(_account.inAppPushruleEvaluator.match(event).highlight, isTrue);
    expect(_account.inAppPushruleEvaluator.match(event).notify, isTrue);
  });

  test('keeps the other silencing rules', () async {
    await _receiveRules([
      {
        'rule_id': teamRoomId,
        'default': false,
        'enabled': true,
        'actions': <Object?>[],
        'conditions': [
          {'kind': 'event_match', 'key': 'room_id', 'pattern': teamRoomId},
        ],
      },
      _pushOffRule(),
      _mentionRule(),
    ]);

    final event = _event(EventTypes.Message, content: mention);

    expect(_account.inAppPushruleEvaluator.match(event).notify, isFalse);
  });

  test('does not silence the ring of a call', () async {
    await _receiveRules([_pushOffRule()]);

    final ring = _event('org.matrix.msc4075.rtc.notification');

    expect(_account.pushruleEvaluator.match(ring).notify, isTrue);
  });
}
