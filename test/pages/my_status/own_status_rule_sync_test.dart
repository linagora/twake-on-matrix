import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/presence/datasources_impl/matrix_own_presence_source.dart';
import 'package:twake_chat/data/presence/datasources_impl/status_preset_store.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/pages/my_status/providers/own_status_controller.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';

class InstantDatabase extends Fake implements DatabaseApi {
  @override
  Future<void> transaction(Future<void> Function() action) => action();
}

class SlowSyncClient extends Fake implements Client {
  SlowSyncClient(this.userID);

  @override
  final String userID;

  bool isMutedOnServer = false;
  final ruleWrites = <bool>[];

  @override
  final Map<String, BasicEvent> accountData = {};

  @override
  final CachedStreamController<BasicEvent> onAccountData =
      CachedStreamController();

  @override
  final CachedStreamController<SyncUpdate> onSync = CachedStreamController();

  @override
  final CachedStreamController<CachedPresence> onPresenceChanged =
      CachedStreamController();

  @override
  Future<void>? get accountDataLoading => null;

  @override
  bool get allPushNotificationsMuted =>
      accountData[EventTypes.PushRules]?.content['muted'] == true;

  @override
  final DatabaseApi database = InstantDatabase();

  @override
  Future<void> handleSync(SyncUpdate sync, {Direction? direction}) async {
    for (final event in sync.accountData ?? <BasicEvent>[]) {
      accountData[event.type] = event;
      onAccountData.add(event);
    }
    onSync.add(sync);
  }

  @override
  bool isLogged() => true;

  @override
  Future<void> setMuteAllPushNotifications(bool muted) async {
    ruleWrites.add(muted);
    isMutedOnServer = muted;
  }

  @override
  Future<GetPresenceResponse> getPresence(String userId) async =>
      GetPresenceResponse(presence: PresenceType.online);

  @override
  Future<void> setPresence(
    String userId,
    PresenceType presence, {
    String? statusMsg,
  }) async {}

  Future<void> syncRule({required bool isMuted}) async {
    final event = BasicEvent(
      type: EventTypes.PushRules,
      content: {'muted': isMuted},
    );
    await handleSync(SyncUpdate(nextBatch: 'next', accountData: [event]));
    await pumpEventQueue();
  }

  Future<void> echoRoomRule(PushRuleState state) async {
    await Room(id: '!room:s', client: this).echoPushRuleState(state);
    await pumpEventQueue();
  }

  Future<void> syncOwnPresence() {
    onPresenceChanged.add(
      CachedPresence(PresenceType.unavailable, null, null, true, userID),
    );
    return pumpEventQueue();
  }
}

class SlowSyncHarness {
  final alice = SlowSyncClient('@alice:s');
  final bob = SlowSyncClient('@bob:s');
  late final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      for (final client in [alice, bob])
        ownStatusRepositoryProvider(client.userID).overrideWithValue(
          OwnStatusRepositoryImpl(
            MatrixOwnPresenceSource(
              client,
              Random(),
              const StatusPresetStore(),
            ),
            const StatusPresetStore(),
            client.userID,
          ),
        ),
    ],
  );

  static Future<SlowSyncHarness> loaded() async {
    final harness = SlowSyncHarness();
    for (final client in [harness.alice, harness.bob]) {
      final provider = ownStatusControllerProvider(client.userID);
      harness.container.listen(provider, (_, _) {});
      await harness.container.read(provider.future);
    }
    return harness;
  }

  StatusPreset shownFor(SlowSyncClient client) => container
      .read(ownStatusControllerProvider(client.userID))
      .requireValue
      .preset;

  StatusPreset get shown => shownFor(alice);

  Future<void> save(StatusPreset preset) => container
      .read(ownStatusControllerProvider(alice.userID).notifier)
      .save(OwnStatus(preset: preset), onAccepted: () {});

  Future<void> saveAndReload(StatusPreset preset) async {
    await save(preset);
    await pumpEventQueue();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Do not disturb stays shown until its rule syncs', _staysShown);
  test('Away saved before the rule syncs unmutes the account', _awayUnmutes);
  test('Do not disturb saved before its removal syncs mutes', _mutesAgain);
  test('two quick saves end on the last one', _twoQuickSaves);
  test('a rule that never syncs keeps the saved status', _neverSyncs);
  test('a rule removed elsewhere after the save is shown', _removedElsewhere);
  test('the other account keeps its own rule', _otherAccount);
  for (final hasRules in [true, false]) {
    test(
      'a room muted before the rule syncs keeps Do not disturb, '
      'push rules known $hasRules',
      () => _roomMutedBeforeSync(hasRules: hasRules),
    );
  }
  test('a rule synced after a room mute is shown', _syncAfterRoomMute);
}

Future<void> _staysShown() async {
  final harness = await SlowSyncHarness.loaded();

  await harness.saveAndReload(StatusPreset.doNotDisturb);
  expect(harness.shown, StatusPreset.doNotDisturb);
  await harness.alice.syncOwnPresence();
  expect(harness.shown, StatusPreset.doNotDisturb);

  await harness.alice.syncRule(isMuted: true);
  expect(harness.shown, StatusPreset.doNotDisturb);
}

Future<void> _awayUnmutes() async {
  final harness = await SlowSyncHarness.loaded();
  await harness.saveAndReload(StatusPreset.doNotDisturb);

  await harness.saveAndReload(StatusPreset.away);

  expect(harness.alice.ruleWrites, [true, false]);
  expect(harness.alice.isMutedOnServer, isFalse);
  expect(harness.shown, StatusPreset.away);
}

Future<void> _mutesAgain() async {
  final harness = await SlowSyncHarness.loaded();
  await harness.saveAndReload(StatusPreset.doNotDisturb);
  await harness.alice.syncRule(isMuted: true);
  await harness.saveAndReload(StatusPreset.away);
  expect(harness.shown, StatusPreset.away);

  await harness.saveAndReload(StatusPreset.doNotDisturb);

  expect(harness.alice.isMutedOnServer, isTrue);
  expect(harness.shown, StatusPreset.doNotDisturb);
}

Future<void> _twoQuickSaves() async {
  final harness = await SlowSyncHarness.loaded();

  await Future.wait([
    harness.save(StatusPreset.doNotDisturb),
    harness.save(StatusPreset.away),
  ]);
  await pumpEventQueue();
  expect(harness.shown, StatusPreset.away);

  await harness.alice.syncRule(isMuted: true);
  expect(harness.shown, StatusPreset.away);
  await harness.alice.syncRule(isMuted: false);

  expect(harness.alice.isMutedOnServer, isFalse);
  expect(harness.shown, StatusPreset.away);
}

Future<void> _neverSyncs() async {
  final harness = await SlowSyncHarness.loaded();
  await harness.saveAndReload(StatusPreset.doNotDisturb);

  for (var reload = 0; reload < 3; reload++) {
    await harness.alice.syncOwnPresence();
  }
  expect(harness.shown, StatusPreset.doNotDisturb);

  await harness.saveAndReload(StatusPreset.away);
  expect(harness.alice.isMutedOnServer, isFalse);
}

Future<void> _removedElsewhere() async {
  final harness = await SlowSyncHarness.loaded();
  await harness.saveAndReload(StatusPreset.doNotDisturb);

  await harness.alice.syncRule(isMuted: true);
  await harness.alice.syncRule(isMuted: false);

  expect(harness.shown, StatusPreset.available);
}

Future<void> _otherAccount() async {
  final harness = await SlowSyncHarness.loaded();
  await harness.saveAndReload(StatusPreset.doNotDisturb);

  await harness.bob.syncRule(isMuted: false);
  await harness.bob.syncOwnPresence();

  expect(harness.shownFor(harness.bob), StatusPreset.available);
  expect(harness.shown, StatusPreset.doNotDisturb);
  expect(harness.bob.ruleWrites, isEmpty);
}

Future<void> _roomMutedBeforeSync({required bool hasRules}) async {
  final harness = await SlowSyncHarness.loaded();
  if (hasRules) await harness.alice.syncRule(isMuted: false);
  await harness.saveAndReload(StatusPreset.doNotDisturb);

  await harness.alice.echoRoomRule(PushRuleState.mentionsOnly);
  expect(harness.shown, StatusPreset.doNotDisturb);
  await harness.alice.echoRoomRule(PushRuleState.notify);
  expect(harness.shown, StatusPreset.doNotDisturb);

  await harness.saveAndReload(StatusPreset.away);

  expect(harness.alice.isMutedOnServer, isFalse);
  expect(harness.shown, StatusPreset.away);
}

Future<void> _syncAfterRoomMute() async {
  final harness = await SlowSyncHarness.loaded();
  await harness.alice.syncRule(isMuted: false);
  await harness.saveAndReload(StatusPreset.doNotDisturb);
  await harness.alice.echoRoomRule(PushRuleState.mentionsOnly);

  await harness.alice.syncRule(isMuted: true);
  await harness.alice.syncRule(isMuted: false);
  expect(harness.shown, StatusPreset.available);

  await harness.alice.echoRoomRule(PushRuleState.notify);
  expect(harness.shown, StatusPreset.available);
}
