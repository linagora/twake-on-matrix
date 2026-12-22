import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/encryption/cross_signing.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/app_state/recovery/unlock_ssss_state.dart';
import 'package:twake_chat/domain/usecase/recovery/unlock_ssss_with_recovery_key_interactor.dart';
import 'package:twake_chat/utils/logging/sentry_tracked_events.dart';

class _Log {
  final steps = <String>[];
}

class _Client extends Fake implements Client {
  _Client(this.log) : encryption = _Encryption(_CrossSigning(log));

  final _Log log;

  @override
  final Encryption encryption;

  @override
  String? get userID => '@me:example.org';

  @override
  String? get deviceID => 'DEVICE';

  @override
  Map<String, DeviceKeysList> get userDeviceKeys => {};

  @override
  Future<void> updateUserDeviceKeys({Set<String>? additionalUsers}) async {
    log.steps.add('updateUserDeviceKeys');
  }
}

class _CrossSigning extends Fake implements CrossSigning {
  _CrossSigning(this.log);

  final _Log log;

  @override
  Future<void> selfSign({
    String? passphrase,
    String? recoveryKey,
    String? keyOrPassphrase,
    OpenSSSS? openSsss,
  }) async {
    log.steps.add('selfSign');
  }
}

class _Encryption extends Fake implements Encryption {
  _Encryption(this.crossSigning);

  @override
  final CrossSigning crossSigning;
}

class _SsssKey extends Fake implements OpenSSSS {
  _SsssKey(this.error);

  final Object? error;

  @override
  Future<void> unlock({
    String? passphrase,
    String? recoveryKey,
    String? keyOrPassphrase,
    bool postUnlock = true,
  }) async {
    if (error != null) throw error!;
  }
}

class _Bootstrap extends Fake implements Bootstrap {
  _Bootstrap(this.client, this.newSsssKey);

  @override
  final Client client;

  @override
  final OpenSSSS? newSsssKey;

  @override
  Future<void> openExistingSsss() async {}
}

void main() {
  late _Log log;
  late _Client client;

  setUp(() {
    log = _Log();
    client = _Client(log);
  });

  Future<UnlockSsssState> run({Object? unlockError}) {
    final bootstrap = _Bootstrap(client, _SsssKey(unlockError));
    return UnlockSsssWithRecoveryKeyInteractor().execute(
      bootstrap: bootstrap,
      recoveryKey: 'key',
    );
  }

  Future<List<String>> loggedFor(String cause) async {
    Logs().outputEvents.clear();

    final state = await run(unlockError: InvalidPassphraseException(cause));

    expect(state, isA<UnlockSsssFailureState>());
    return Logs().outputEvents.map((e) => e.title).toList();
  }

  for (final cause in [
    'Incorrect parity',
    'Incorrect prefix',
    'Incorrect length',
    'Inalid key',
    'Tried to unlock with passphrase while key does not have a passphrase',
  ]) {
    test('wrong user input ($cause) is not tracked', () async {
      expect(
        await loggedFor(cause),
        isNot(contains(SentryTrackedEvents.unableToUnlockSsss.message)),
      );
    });
  }

  for (final cause in [
    'Key has no content!',
    'Unknown Algorithm',
    'Unknown algorithm',
    'Passphrase info without salt',
    'Passphrase info without iterations',
  ]) {
    test('broken server state ($cause) is tracked', () async {
      expect(
        await loggedFor(cause),
        contains(SentryTrackedEvents.unableToUnlockSsss.message),
      );
    });
  }

  test('another unlock error returns a failure and is tracked', () async {
    Logs().outputEvents.clear();

    final state = await run(unlockError: StateError('boom'));

    expect(state, isA<UnlockSsssFailureState>());
    expect(
      Logs().outputEvents.map((e) => e.title),
      contains(SentryTrackedEvents.unableToUnlockSsss.message),
    );
  });

  test('the device keys are fetched before this device self-signs when '
      'they are missing', () async {
    final state = await run();

    expect(state, isA<UnlockSsssSuccessState>());
    expect(log.steps, ['updateUserDeviceKeys', 'selfSign']);
  });
}
