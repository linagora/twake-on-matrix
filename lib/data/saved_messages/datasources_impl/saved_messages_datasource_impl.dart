import 'dart:async';

import 'package:async/async.dart';
import 'package:collection/collection.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/saved_messages/datasources/saved_messages_datasource.dart';
import 'package:twake_chat/data/saved_messages/models/saved_messages_content.dart';
import 'package:twake_chat/data/saved_messages/sources/saved_messages_sessions.dart';
import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';
import 'package:twake_chat/domain/saved_messages/exceptions/saved_messages_exception.dart';
import 'package:twake_chat/domain/saved_messages/repositories/saved_messages_repository.dart';

class SavedMessagesDatasourceImpl implements SavedMessagesDatasource {
  const SavedMessagesDatasourceImpl(this._client, this._sessions);

  final Client? _client;
  final SavedMessagesSessions _sessions;

  static const _type = SavedMessagesContent.accountDataType;

  @override
  Stream<List<SavedMessageRef>> watchSavedMessages() async* {
    final client = _client;
    if (client == null) {
      yield const [];
      return;
    }
    await client.accountDataLoading?.then((_) {}, onError: _logUnreadable);
    yield* _follow(client).distinct(const ListEquality().equals);
  }

  Stream<List<SavedMessageRef>> _follow(Client client) =>
      Stream.multi((controller) {
        final changes = StreamGroup.merge([
          client.onSync.stream.where(_touches),
          _sessions.of(client).changes,
        ]).listen((_) => controller.add(_current(client)));
        controller
          ..onCancel = changes.cancel
          ..add(_current(client));
      });

  @override
  List<SavedMessageRef> readSavedMessages() {
    final client = _client;
    return client == null ? const [] : _current(client);
  }

  @override
  Future<void> updateSavedMessages(SavedMessagesChange change) async {
    final client = _client;
    if (client == null) throw const SavedMessagesNoAccountException();
    await _sessions.of(client).serialize(() => _update(client, change));
  }

  Future<void> _update(Client client, SavedMessagesChange change) async {
    final userId = client.userID;
    if (userId == null) throw const SavedMessagesNoAccountException();
    final before = _synced(client);
    try {
      final latest = await _readServerContent(client, userId);
      final refs = change(_parse(latest));
      await client.setAccountData(
        userId,
        _type,
        SavedMessagesContent.toAccountData(latest, refs),
      );
      _holdUntilSynced(client, refs);
      if (!_isSynced(client, before)) unawaited(_reconcile(client));
    } on Exception catch (exception, stackTrace) {
      Logs().e(
        'SavedMessagesDatasourceImpl::updateSavedMessages',
        exception,
        stackTrace,
      );
      throw SaveMessageFailedException(cause: exception);
    }
  }

  Future<Map<String, Object?>?> _readServerContent(
    Client client,
    String userId,
  ) async {
    try {
      return await client.getAccountData(userId, _type);
    } on MatrixException catch (exception) {
      if (exception.error != MatrixError.M_NOT_FOUND) rethrow;
      return null;
    }
  }

  void _holdUntilSynced(Client client, List<SavedMessageRef> refs) {
    final session = _sessions.of(client);
    if (_isSynced(client, refs)) return session.release();
    session.hold(
      refs,
      syncs: client.onSync.stream.where(
        (update) => session.isServerUnread || _touches(update),
      ),
      onSync: () => unawaited(_reconcile(client)),
    );
  }

  Future<void> _reconcile(Client client) =>
      _sessions.of(client).serialize(() async {
        final held = _sessions.of(client).held;
        final userId = client.userID;
        if (held == null) return;
        if (userId == null || _isSynced(client, held)) {
          return _sessions.of(client).release();
        }
        try {
          final server = await _readServerContent(client, userId);
          _holdUntilSynced(client, _parse(server));
        } on Exception catch (exception, stackTrace) {
          _sessions.of(client).markServerUnread();
          Logs().w(
            'SavedMessagesDatasourceImpl: saved messages not reconciled',
            exception,
            stackTrace,
          );
        }
      });

  bool _isSynced(Client client, List<SavedMessageRef> refs) =>
      const ListEquality<SavedMessageRef>().equals(_synced(client), refs);

  List<SavedMessageRef> _current(Client client) =>
      _sessions.of(client).held ?? _synced(client);

  List<SavedMessageRef> _synced(Client client) =>
      _parse(client.accountData[_type]?.content);

  List<SavedMessageRef> _parse(Map<String, Object?>? content) {
    final parsed = SavedMessagesContent.fromAccountData(content);
    if (parsed.isMalformed) {
      Logs().w('SavedMessagesDatasourceImpl: skipped malformed saved messages');
    }
    return parsed.refs;
  }

  bool _touches(SyncUpdate update) =>
      update.accountData?.any((data) => data.type == _type) ?? false;

  void _logUnreadable(Object exception, StackTrace stackTrace) => Logs().w(
    'SavedMessagesDatasourceImpl: account data unreadable',
    exception,
    stackTrace,
  );
}
