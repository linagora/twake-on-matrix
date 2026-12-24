import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/encryption/utils/stored_inbound_group_session.dart';
import 'package:matrix/matrix.dart';

class FakeKeyBackup {
  FakeKeyBackup({
    int waiting = 0,
    this.enabled = true,
    this.unlocked = true,
    this.accepts = true,
  }) : waiting = [for (var i = 0; i < waiting; i++) 'session$i'];

  static const _batch = 50;

  final List<String> waiting;
  final bool enabled;
  bool unlocked;
  bool accepts;
  int uploads = 0;

  late final Encryption encryption = _FakeEncryption(this);
  late final DatabaseApi database = _FakeDatabase(this);
}

class _FakeEncryption extends Fake implements Encryption {
  _FakeEncryption(FakeKeyBackup backup) : keyManager = _FakeKeyManager(backup);

  @override
  final KeyManager keyManager;
}

class _FakeKeyManager extends Fake implements KeyManager {
  _FakeKeyManager(this._backup);

  final FakeKeyBackup _backup;

  @override
  bool get enabled => _backup.enabled;

  @override
  Future<bool> isCached() async => _backup.unlocked;

  @override
  Future<void> uploadInboundGroupSessions({
    bool skipIfInProgress = false,
  }) async {
    _backup.uploads++;
    if (!_backup.unlocked || !_backup.accepts) return;
    _backup.waiting.removeRange(
      0,
      _backup.waiting.length.clamp(0, FakeKeyBackup._batch),
    );
  }
}

class _FakeDatabase extends Fake implements DatabaseApi {
  _FakeDatabase(this._backup);

  final FakeKeyBackup _backup;

  @override
  Future<List<StoredInboundGroupSession>>
  getInboundGroupSessionsToUpload() async => [
    for (final id in _backup.waiting.take(FakeKeyBackup._batch))
      StoredInboundGroupSession(
        roomId: '!room:x',
        sessionId: id,
        pickle: '',
        content: '',
        indexes: '',
        allowedAtIndex: '',
        senderKey: '',
        senderClaimedKeys: '',
      ),
  ];
}
