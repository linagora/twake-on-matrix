import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/private_receipts/models/private_receipts_content.dart';

class PrivateReceiptsGate {
  PrivateReceiptsGate(this._client) {
    _client.onSync.stream.where((update) => update.nextBatch.isNotEmpty).listen(
      (_) {
        if (!_synced.isCompleted) _synced.complete();
      },
    );
  }

  static const _firstSyncWait = Duration(seconds: 10);

  final Client _client;
  Completer<void> _synced = Completer();

  bool get _isPrivate => const PrivateReceiptsContent().read(
    _client.accountData[PrivateReceiptsContent.type]?.content,
  );

  Future<bool> allowsPublic() async {
    if (_isPrivate) return false;
    await _synced.future.timeout(_firstSyncWait, onTimeout: () {});
    return _synced.isCompleted && !_isPrivate;
  }

  void reset() => _synced = Completer();
}
