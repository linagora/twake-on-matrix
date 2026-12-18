import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix_api_lite/utils/logs.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/exceptions/own_status_exception.dart';
import 'package:twake_chat/pages/my_status/providers/own_status_controller.dart';

import '../../domain/presence/fake_own_status_repository.dart';

typedef TwoSaves = ({
  Completer<void> first,
  Completer<void> second,
  Future<void> savingFirst,
  Future<void> savingSecond,
});

class OwnStatusHarness {
  final alice = FakeOwnStatusRepository(message: 'Old');
  final bob = FakeOwnStatusRepository(message: 'Bob');
  final provider = ownStatusControllerProvider('@alice:s');
  late final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      ownStatusRepositoryProvider('@alice:s').overrideWithValue(alice),
      ownStatusRepositoryProvider('@bob:s').overrideWithValue(bob),
    ],
  );

  static Future<OwnStatusHarness> loaded() async {
    final harness = OwnStatusHarness();
    harness.container.listen(harness.provider, (_, _) {});
    await harness.container.read(harness.provider.future);
    return harness;
  }

  OwnStatus get shown => container.read(provider).requireValue;

  int get publishCount =>
      alice.calls.where((call) => call.startsWith('publish')).length;

  Future<void> save(String message) => container
      .read(provider.notifier)
      .save(
        OwnStatus(preset: StatusPreset.away, message: message),
        onAccepted: () {},
      );

  Future<TwoSaves> startTwoSaves() async {
    final first = alice.publishGate = Completer<void>();
    final savingFirst = save('First');
    await pumpEventQueue();
    final second = alice.publishGate = Completer<void>();
    final savingSecond = save('Second');
    await pumpEventQueue();
    return (
      first: first,
      second: second,
      savingFirst: savingFirst,
      savingSecond: savingSecond,
    );
  }

  Future<void> changeOnServer(String message) async {
    alice.message = message;
    alice.changes.add(null);
    await pumpEventQueue();
  }
}

void main() {
  test('an unexpected failure shows the confirmed status', _unexpectedFailure);
  test('a change from another device is read again', _readsChange);
  test('a second save waits until the first ends', _savesInTurn);
  test('a waiting save ends quietly when the account left', _waitingSaveLeft);
  test('an error from the change stream keeps later reads', _streamException);
  test('an Error from the change stream is not swallowed', _streamError);
  test('a save never touches the other account', _otherAccount);
  test('a failed read again keeps the status and logs no text', _failedRead);
  test('reading again after the account left ends quietly', _readAfterLeft);
  test('a retried first read still follows changes', _retriedFollowsChanges);
  test('a failed read during the first load keeps it', _failedReadWhileLoading);
  test('saves started together run one at a time', _savesTogether);
  for (final (order, isSavedFirst) in [('before', true), ('during', false)]) {
    test(
      'a save started $order a rebuild keeps its draft shown',
      () => _saveAroundRebuild(isSavedFirst: isSavedFirst),
    );
  }
}

Future<void> _unexpectedFailure() async {
  final harness = await OwnStatusHarness.loaded();
  harness.alice
    ..unexpectedPublishFailure = const FormatException('bug')
    ..readGate = Completer<void>();

  await expectLater(harness.save('New'), throwsA(isA<FormatException>()));

  expect(harness.shown.message, 'Old');
  harness.alice.readGate!.complete();
}

Future<void> _readsChange() async {
  final harness = await OwnStatusHarness.loaded();

  await harness.changeOnServer('From the web');

  expect(harness.shown.message, 'From the web');
}

Future<void> _savesInTurn() async {
  final harness = await OwnStatusHarness.loaded();
  final (:first, :second, :savingFirst, :savingSecond) = await harness
      .startTwoSaves();
  expect(harness.publishCount, 1);

  first.complete();
  await savingFirst;
  await pumpEventQueue();
  expect(harness.publishCount, 2);

  second.complete();
  await savingSecond;
  expect(harness.shown.message, 'Second');
}

Future<void> _waitingSaveLeft() async {
  final harness = await OwnStatusHarness.loaded();
  final (:first, second: _, :savingFirst, :savingSecond) = await harness
      .startTwoSaves();

  harness.container.dispose();
  first.complete();
  await savingFirst;

  await expectLater(savingSecond, completes);
  expect(harness.publishCount, 1);
}

Future<void> _streamException() async {
  final harness = await OwnStatusHarness.loaded();
  harness.alice.changes.addError(const OwnStatusReadException('offline'));
  await pumpEventQueue();

  await harness.changeOnServer('From the web');

  expect(harness.shown.message, 'From the web');
}

Future<void> _streamError() async {
  final errors = <Object>[];
  await runZonedGuarded(() async {
    final harness = await OwnStatusHarness.loaded();
    harness.alice.changes.addError(StateError('bug'));
    await pumpEventQueue();
  }, (error, _) => errors.add(error));

  expect(errors, [isA<StateError>()]);
}

Future<void> _otherAccount() async {
  final harness = await OwnStatusHarness.loaded();
  final other = ownStatusControllerProvider('@bob:s');
  harness.container.listen(other, (_, _) {});
  await harness.container.read(other.future);
  final held = harness.alice.publishGate = Completer<void>();
  final saving = harness.save('New');
  await pumpEventQueue();

  await harness.container
      .read(other.notifier)
      .save(
        const OwnStatus(preset: StatusPreset.away, message: 'Gym'),
        onAccepted: () {},
      );

  expect(harness.container.read(other).requireValue.message, 'Gym');
  expect(harness.bob.calls.where((c) => c.contains('New')), isEmpty);
  held.complete();
  await saving;
  expect(harness.shown.message, 'New');
}

Future<void> _failedRead() async {
  final harness = await OwnStatusHarness.loaded();
  Logs().outputEvents.clear();
  harness.alice.isReadFailing = true;

  await harness.changeOnServer('From the web');

  expect(harness.container.read(harness.provider).hasError, isFalse);
  expect(harness.shown.message, 'Old');
  final warnings = Logs().outputEvents.where((e) => e.level == Level.warning);
  expect(warnings.map((e) => e.title), ['Failed to read the own status again']);
  final logged = warnings.single.toFormattedString();
  expect(logged, isNot(contains('From the web')));
  expect(logged, isNot(contains('@alice')));
}

Future<void> _readAfterLeft() async {
  final alice = FakeOwnStatusRepository(message: 'Old');
  var isSignedIn = true;
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      ownStatusRepositoryProvider('@alice:s').overrideWith((ref) {
        if (!isSignedIn) throw const NoActiveClientException();
        return alice;
      }),
    ],
  );
  final provider = ownStatusControllerProvider('@alice:s');
  container.listen(provider, (_, _) {});
  await container.read(provider.future);
  final controller = container.read(provider.notifier);

  isSignedIn = false;
  container.invalidate(ownStatusRepositoryProvider('@alice:s'));

  final reads = alice.readCount;
  controller.refresh();
  await pumpEventQueue();

  expect(alice.readCount, reads);
}

Future<void> _retriedFollowsChanges() async {
  final harness = OwnStatusHarness()..alice.isReadFailing = true;
  harness.container.listen(harness.provider, (_, _) {});
  await expectLater(
    harness.container.read(harness.provider.future),
    throwsA(isA<OwnStatusReadException>()),
  );
  harness.alice.isReadFailing = false;

  harness.container.invalidate(harness.provider);
  await harness.container.read(harness.provider.future);
  final reads = harness.alice.readCount;
  await harness.changeOnServer('From the web');

  expect(harness.shown.message, 'From the web');
  expect(harness.alice.readCount, reads + 1);
}

Future<void> _failedReadWhileLoading() async {
  final harness = OwnStatusHarness()..alice.isHoldingCalls = true;
  harness.container.listen(harness.provider, (_, _) {});
  final loading = harness.container.read(harness.provider.future);
  await pumpEventQueue();
  harness.alice.changes.add(null);
  await pumpEventQueue();

  harness.alice.isReadFailing = true;
  harness.alice.held.last.gate.complete();
  await pumpEventQueue();
  expect(harness.container.read(harness.provider).isLoading, isTrue);
  expect(harness.container.read(harness.provider).hasError, isFalse);

  harness.alice.isReadFailing = false;
  harness.alice.held.first.gate.complete();
  expect((await loading).message, 'Old');
}

Future<void> _savesTogether() async {
  final harness = await OwnStatusHarness.loaded();
  harness.alice.isHoldingCalls = true;
  final saves = Future.wait(['One', 'Two', 'Three'].map(harness.save));

  for (final message in ['One', 'Two', 'Three']) {
    await pumpEventQueue();
    expect(harness.alice.held.map((call) => call.isRead), [false]);
    expect(harness.shown.message, message);
    harness.alice.held.removeLast().gate.complete();
  }
  harness.alice.isHoldingCalls = false;
  await saves;
  await pumpEventQueue();
  expect(harness.shown.message, 'Three');
}

Future<void> _saveAroundRebuild({required bool isSavedFirst}) async {
  final harness = await OwnStatusHarness.loaded();
  harness.alice.isHoldingCalls = true;
  final Future<void> saving;
  if (isSavedFirst) {
    saving = harness.save('New');
    await pumpEventQueue();
    harness.container.invalidate(harness.provider);
  } else {
    harness.container.invalidate(harness.provider);
    await pumpEventQueue();
    saving = harness.save('New');
  }
  await pumpEventQueue();

  harness.alice.held.firstWhere((call) => call.isRead).gate.complete();
  await pumpEventQueue();
  expect(harness.shown.message, 'New');

  harness.alice.isHoldingCalls = false;
  for (final call in harness.alice.held.where((call) => !call.isRead)) {
    call.gate.complete();
  }
  await saving;
  await pumpEventQueue();
  expect(harness.shown.message, 'New');
}
