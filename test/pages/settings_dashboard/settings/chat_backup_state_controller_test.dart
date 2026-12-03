import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_state_providers.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';

import '../../../providers/fake_active_account.dart';
import 'settings_fakes.dart';

// The need (reviewers nqhhdev and jbrnzl, PR #3861): the backup state belongs
// to one account, and an answer that comes late from an older check never
// replaces the result of the check that replaced it.

class _BrokenCheckClient extends FakeSettingsClient {
  _BrokenCheckClient(super.userID);

  @override
  Future<void>? get accountDataLoading => Future.error(StateError('boom'));
}

/// The backup state of a session, started on [first] (needs a backup: the
/// session is unknown), watched from its first state. The state is keyed by
/// the user id: [switchTo] watches the entry of the new active account.
class _Backup {
  _Backup(this.tester, Client first) {
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        ...activeAccountOverridesFollowing(),
        reportFailureProvider.overrideWithValue((e, s, what) {}),
      ],
    );
    container.read(fakeActiveAccountProvider.notifier).set(first);
    _watch(first.userID!);
  }

  final WidgetTester tester;
  late final ProviderContainer container;
  late String _userId;
  ProviderSubscription<AsyncValue<bool?>>? _subscription;
  final seen = <AsyncValue<bool?>>[];

  void _watch(String userId) {
    _subscription?.close();
    _userId = userId;
    _subscription = container.listen(
      chatBackupStateControllerProvider(userId),
      (_, next) => seen.add(next),
      fireImmediately: true,
    );
  }

  AsyncValue<bool?> get state =>
      container.read(chatBackupStateControllerProvider(_userId));

  /// Riverpod rebuilds a provider on a zero-duration timer when no widget
  /// tree drives it, so the fake clock must advance, not only draw a frame.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(Duration.zero);
    }
  }

  /// The check gives up waiting, as it does offline.
  Future<void> giveUp() async {
    await tester.pump(ChatBackupStateController.checkTimeout);
    await settle();
  }

  Future<void> switchTo(Client next) async {
    container.read(fakeActiveAccountProvider.notifier).set(next);
    _watch(next.userID!);
    await settle();
  }

  Future<void> refresh() async {
    container
        .read(chatBackupStateControllerProvider(_userId).notifier)
        .refresh();
    await settle();
  }
}

FakeSettingsClient _needsBackup(String id) =>
    FakeSettingsClient(id)..isUnknownSession = true;

FakeSettingsClient _backupOn(String id) => FakeSettingsClient(id);

void main() {
  group('the state belongs to one account', () {
    for (final (name, makeB) in <(String, FakeSettingsClient Function())>[
      (
        'a check that does not answer in time',
        () => _backupOn('@b:x')..accountDataLoading = Completer<void>().future,
      ),
      ('a check that throws', () => _BrokenCheckClient('@b:x')),
    ]) {
      testWidgets('A known, then B with $name: never A\'s value', (
        tester,
      ) async {
        final backup = _Backup(tester, _needsBackup('@a:x'));
        await backup.settle();
        expect(backup.state.value, isTrue, reason: 'A is known');

        backup.seen.clear();
        await backup.switchTo(makeB());
        await backup.giveUp();

        expect(backup.seen.first.isLoading, isTrue);
        expect(
          backup.seen.map((s) => s.value),
          everyElement(isNot(isTrue)),
          reason: 'the value of A is never shown for B',
        );
        expect(backup.state, isA<AsyncData<bool?>>());
        expect(backup.state.value, isNull, reason: 'unknown');
      });
    }

    testWidgets('back on A, its own value is there on the first frame', (
      tester,
    ) async {
      final a = _needsBackup('@a:x');
      final backup = _Backup(tester, a);
      await backup.settle();
      await backup.switchTo(_backupOn('@b:x'));
      expect(backup.state.value, isFalse, reason: 'B has its own value');

      backup.seen.clear();
      await backup.switchTo(a);

      expect(backup.seen.first.value, isTrue, reason: 'A, with no new check');
      expect(backup.state.value, isTrue);
    });

    testWidgets('a refresh on the same account keeps its previous value', (
      tester,
    ) async {
      final a = _needsBackup('@a:x');
      final backup = _Backup(tester, a);
      await backup.settle();
      expect(backup.state.value, isTrue);

      a.accountDataLoading = Completer<void>().future;
      await backup.refresh();
      expect(backup.state.value, isTrue, reason: 'while it checks');

      await backup.giveUp();
      expect(backup.state.value, isTrue, reason: 'after no answer in time');
    });
  });

  group('a late answer', () {
    testWidgets('with no rebuild in between still applies', (tester) async {
      final a = _backupOn('@a:x');
      final hold = Completer<void>();
      a.accountDataLoading = hold.future;
      final backup = _Backup(tester, a);
      await backup.giveUp();
      expect(backup.state.value, isNull);

      a.isUnknownSession = true;
      hold.complete();
      await backup.settle();

      expect(backup.state.value, isTrue);
    });

    testWidgets('from before a refresh does not overwrite the new result', (
      tester,
    ) async {
      final a = _backupOn('@a:x');
      final hold = Completer<void>();
      a.accountDataLoading = hold.future;
      final backup = _Backup(tester, a);
      await backup.giveUp();

      a.accountDataLoading = Future.value();
      await backup.refresh();
      expect(backup.state.value, isFalse, reason: 'the refresh answered');

      a.isUnknownSession = true; // what the old check will find
      hold.complete();
      await backup.settle();

      expect(backup.state.value, isFalse);
    });

    testWidgets('from account A does not overwrite the result of B', (
      tester,
    ) async {
      final a = _backupOn('@a:x');
      final hold = Completer<void>();
      a.accountDataLoading = hold.future;
      final backup = _Backup(tester, a);
      await backup.giveUp();

      await backup.switchTo(_backupOn('@b:x'));
      expect(backup.state.value, isFalse, reason: 'B answered');

      a.isUnknownSession = true;
      hold.complete();
      await backup.settle();

      expect(backup.state.value, isFalse);
    });
  });
}
