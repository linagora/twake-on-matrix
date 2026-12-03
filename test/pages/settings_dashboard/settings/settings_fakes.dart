import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/encryption/cross_signing.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/domain/profile/repositories/profile_repository.dart';

typedef ProfileAnswer = Future<AccountProfile?> Function();

ProfileAnswer loaded(AccountProfile? profile) =>
    () => Future.value(profile);

ProfileAnswer failing() =>
    () => Future.error(Exception('offline'));

/// The own-profile lookups of a test, answered per user: each lookup of a
/// user takes that user's next answer; once they run out, the lookup never
/// ends, as on a slow network. [through] is the repository as a given client
/// sees it, so [crossed] lists every lookup that went through the client of
/// another account.
class FakeOwnProfiles {
  FakeOwnProfiles(this.answers);

  final Map<String, List<ProfileAnswer>> answers;
  final _taken = <String, int>{};
  final calls = <({String? clientUser, String user})>[];

  int callsFor(String user) => calls.where((c) => c.user == user).length;

  List<({String? clientUser, String user})> get crossed =>
      calls.where((c) => c.clientUser != c.user).toList();

  ProfileRepository through(Client? client) => _Repository(this, client);
}

class _Repository extends Fake implements ProfileRepository {
  _Repository(this._profiles, this._client);

  final FakeOwnProfiles _profiles;
  final Client? _client;

  @override
  Future<AccountProfile?> fetchProfile(String userId, {bool fresh = false}) {
    _profiles.calls.add((clientUser: _client?.userID, user: userId));
    final i = _profiles._taken[userId] = (_profiles._taken[userId] ?? 0) + 1;
    final queue = _profiles.answers[userId] ?? const [];
    return i <= queue.length
        ? queue[i - 1]()
        : Completer<AccountProfile?>().future;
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
  bool isUnknownSession = false;

  @override
  final CachedStreamController<BasicEvent> onAccountData =
      CachedStreamController();
}
