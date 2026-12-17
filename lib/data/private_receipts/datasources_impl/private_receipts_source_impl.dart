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
    var seen = client.accountData[PrivateReceiptsContent.type];
    await client.setAccountData(
      client.userID!,
      PrivateReceiptsContent.type,
      content,
    );
    var echo = content;
    if (!identical(client.accountData[PrivateReceiptsContent.type], seen)) {
      if (!enabled) return;
      seen = client.accountData[PrivateReceiptsContent.type];
      echo = await _stored(client) ?? content;
      if (!identical(client.accountData[PrivateReceiptsContent.type], seen)) {
        return;
      }
    }
    try {
      await client.handleSync(
        SyncUpdate(
          nextBatch: '',
          accountData: [
            BasicEvent(type: PrivateReceiptsContent.type, content: echo),
          ],
        ),
      );
    } on Exception catch (exception, stackTrace) {
      Logs().w('PrivateReceiptsSourceImpl::save', exception, stackTrace);
      if (!identical(client.accountData[PrivateReceiptsContent.type], seen)) {
        return;
      }
      client.accountData[PrivateReceiptsContent.type] = BasicEvent(
        type: PrivateReceiptsContent.type,
        content: echo,
      );
      _unechoedSaves.add(_content.read(echo));
    }
  }

  Future<Map<String, Object?>?> _stored(Client client) async {
    try {
      return await client.getAccountData(
        client.userID!,
        PrivateReceiptsContent.type,
      );
    } on Exception catch (exception, stackTrace) {
      Logs().w('PrivateReceiptsSourceImpl::save', exception, stackTrace);
      return null;
    }
  }
}
