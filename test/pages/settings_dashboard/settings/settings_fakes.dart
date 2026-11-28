import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/encryption/cross_signing.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/contact/datasources/matrix_profile_datasource.dart';

/// The profile port. Each lookup takes the next answer; once they run out,
/// the lookup never ends, as on a slow network.
class FakeProfiles implements MatrixProfileDatasource {
  FakeProfiles(this.answers);

  final List<Future<MatrixUserProfile?>> answers;
  int calls = 0;

  @override
  Future<MatrixUserProfile?> fetchProfile(
    String matrixId, {
    bool fresh = false,
  }) {
    final i = calls++;
    return i < answers.length
        ? answers[i]
        : Completer<MatrixUserProfile?>().future;
  }
}

/// Keys in the cache, cross-signing on, a verified session: the backup is on.
class _CachedKeys extends Fake implements KeyManager {
  @override
  Future<bool> isCached() async => true;
}

class _CrossSigningOn extends Fake implements CrossSigning {
  @override
  bool get enabled => true;

  @override
  Future<bool> isCached() async => true;
}

class _BackupOnEncryption extends Fake implements Encryption {
  @override
  final KeyManager keyManager = _CachedKeys();

  @override
  final CrossSigning crossSigning = _CrossSigningOn();
}

/// A synced account whose chat backup is on. With [encryptionEnabled] false
/// the backup check ends without a result.
class FakeSettingsClient extends Fake implements Client {
  FakeSettingsClient(this.userID);

  @override
  final String userID;

  /// What the backup check waits on: a spec holds it to keep the check
  /// running.
  @override
  Future<void>? accountDataLoading = Future.value();

  @override
  bool encryptionEnabled = true;

  @override
  Uri? get homeserver => null;

  @override
  Future<void>? get userDeviceKeysLoading => null;

  @override
  String? get prevBatch => 'batch';

  @override
  final Encryption encryption = _BackupOnEncryption();

  @override
  bool get isUnknownSession => false;

  @override
  final CachedStreamController<BasicEvent> onAccountData =
      CachedStreamController();
}
