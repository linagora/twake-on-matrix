import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:rxdart/rxdart.dart';
import 'package:twake_chat/data/private_receipts/models/private_receipts_content.dart';
import 'package:twake_chat/domain/private_receipts/exceptions/private_receipts_exception.dart';
import 'package:twake_chat/domain/private_receipts/sources/private_receipts_source.dart';

class PrivateReceiptsSourceImpl implements PrivateReceiptsSource {
  PrivateReceiptsSourceImpl(this._client);

  final Client? _client;

  final _unechoedSaves = StreamController<bool>.broadcast(sync: true);

  static const _content = PrivateReceiptsContent();

  @override
  Stream<bool> watch() => _watch().distinct();

  Stream<bool> _watch() async* {
    final client = _client;
    if (client == null) return;
    await client.accountDataLoading?.then((_) {}, onError: (_) {});
    yield* client.onSync.stream
        .where(
          (update) =>
              update.accountData?.any(
                (data) => data.type == PrivateReceiptsContent.type,
              ) ??
              false,
        )
        .map((_) => _saved(client))
        .startWith(_saved(client))
        .mergeWith([_unechoedSaves.stream]);
  }

  bool _saved(Client client) =>
      _content.read(client.accountData[PrivateReceiptsContent.type]?.content);

  @override
  Future<void> save({required bool enabled}) async {
    final client = _client;
    if (client == null || client.prevBatch == null) {
      throw const PrivateReceiptsSaveFailed();
    }
    try {
      await _store(client, enabled: enabled);
    } on Exception catch (exception, stackTrace) {
      Logs().w('PrivateReceiptsSourceImpl::save', exception, stackTrace);
      throw const PrivateReceiptsSaveFailed();
    }
  }

  Future<void> _store(Client client, {required bool enabled}) async {
    final content = _content.write(enabled: enabled);
    final before = client.accountData[PrivateReceiptsContent.type];
    await client.setAccountData(
      client.userID!,
      PrivateReceiptsContent.type,
      content,
    );
    if (!enabled &&
        !identical(client.accountData[PrivateReceiptsContent.type], before)) {
      return;
    }
    try {
      await client.handleSync(
        SyncUpdate(
          nextBatch: '',
          accountData: [
            BasicEvent(type: PrivateReceiptsContent.type, content: content),
          ],
        ),
      );
    } on Exception catch (exception, stackTrace) {
      Logs().w('PrivateReceiptsSourceImpl::save', exception, stackTrace);
      client.accountData[PrivateReceiptsContent.type] = BasicEvent(
        type: PrivateReceiptsContent.type,
        content: content,
      );
      _unechoedSaves.add(enabled);
    }
  }
}
