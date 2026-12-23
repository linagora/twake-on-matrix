import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/presence/datasources/presence_datasource.dart';
import 'package:twake_chat/data/presence/datasources_impl/do_not_disturb_reader.dart';
import 'package:twake_chat/data/presence/extensions/loggable_exception_extension.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';

class PresenceDatasourceImpl implements PresenceDatasource {
  PresenceDatasourceImpl(this._client, {DoNotDisturbReader? doNotDisturbReader})
    : _reader = doNotDisturbReader;

  final Client? _client;
  DoNotDisturbReader? _reader;

  @override
  Stream<PersonPresence?> watchPresence(
    String userId, {
    required bool readFromServer,
  }) {
    final client = _client;
    if (client == null) return Stream.value(null);
    StreamSubscription<CachedPresence>? changes;
    _DoNotDisturbAwareEmitter? emitter;
    late final StreamController<PersonPresence?> controller;
    controller = StreamController<PersonPresence?>(
      onListen: () {
        var hasChanged = false;
        final awareEmitter = emitter = _DoNotDisturbAwareEmitter(
          _reader ??= DoNotDisturbReader(client),
          userId,
          controller,
        );
        void addRead(CachedPresence? presence) {
          if (hasChanged) return;
          if (presence == null) {
            controller.add(null);
          } else {
            awareEmitter.add(presence);
          }
        }

        // Listen before reading: a change that lands during the reads wins
        changes = client.onPresenceChanged.stream
            .where((presence) => presence.userid == userId)
            .listen((presence) {
              hasChanged = true;
              awareEmitter.add(presence, refresh: true);
            });
        _read(
          client,
          userId,
          addRead,
          readFromServer: readFromServer,
        ).catchError(controller.addError);
      },
      onCancel: () {
        emitter?.dispose();
        return changes?.cancel();
      },
    );
    return controller.stream;
  }

  /// The cached presence at once when known, then the server's.
  static Future<void> _read(
    Client client,
    String userId,
    void Function(CachedPresence?) add, {
    required bool readFromServer,
  }) async {
    final cached = await client.fetchCurrentPresence(
      userId,
      fetchOnlyFromCached: true,
    );
    if (!readFromServer) {
      add(cached);
      return;
    }
    final isKnown = !_isNeverSeen(cached);
    if (isKnown) add(cached);
    try {
      final response = await client.getPresence(userId);
      add(CachedPresence.fromPresenceResponse(response, userId));
    } on Exception catch (e) {
      Logs().w('Failed to read the presence of $userId', e.withoutReplyText);
      if (!isKnown) add(null);
    }
  }

  static bool _isNeverSeen(CachedPresence presence) =>
      presence.presence == PresenceType.offline &&
      presence.lastActiveTimestamp == null &&
      presence.statusMsg == null &&
      presence.currentlyActive == null;

  static PersonPresence toPersonPresence(CachedPresence presence) {
    final isOnline =
        presence.presence == PresenceType.online ||
        presence.currentlyActive == true;
    final statusMessage = presence.statusMsg?.trim();
    return PersonPresence(
      status: isOnline
          ? PresenceStatus.online
          : presence.presence == PresenceType.unavailable
          ? PresenceStatus.away
          : PresenceStatus.offline,
      lastActiveAt: presence.lastActiveTimestamp,
      statusMessage: statusMessage == null || statusMessage.isEmpty
          ? null
          : statusMessage,
    );
  }
}

class _DoNotDisturbAwareEmitter {
  _DoNotDisturbAwareEmitter(this._reader, this._userId, this._controller);

  final DoNotDisturbReader _reader;
  final String _userId;
  final StreamController<PersonPresence?> _controller;
  int _ticket = 0;
  PersonPresence? _shown;
  Timer? _recheck;
  var _isDisposed = false;
  var _rechecks = 0;
  static const _maxRechecks = 10;

  void add(CachedPresence cached, {bool refresh = false}) {
    if (_isDisposed) return;
    final ticket = ++_ticket;
    _rechecks = 0;
    _recheck?.cancel();
    final presence = PresenceDatasourceImpl.toPersonPresence(cached);
    final isAway = presence.status == PresenceStatus.away;
    if (!isAway || _shown?.status != PresenceStatus.doNotDisturb) {
      _show(presence);
    }
    if (isAway) _resolve(ticket, presence, refresh: refresh);
  }

  void dispose() {
    _isDisposed = true;
    _recheck?.cancel();
  }

  void _resolve(int ticket, PersonPresence presence, {required bool refresh}) {
    unawaited(
      _reader
          .isOn(_userId, refresh: refresh, isWanted: () => !_isDisposed)
          .then((isOn) {
            if (ticket != _ticket || _isDisposed) return;
            final next = isOn
                ? presence.copyWith(status: PresenceStatus.doNotDisturb)
                : presence;
            if (next != _shown) _show(next);
            if (_rechecks < _maxRechecks) {
              final attempt = _rechecks++;
              _recheck = Timer(
                _reader.recheckDelay(attempt),
                () => _recheckPastHold(ticket, presence, attempt),
              );
            }
          })
          .catchError(_controller.addError),
    );
  }

  void _recheckPastHold(int ticket, PersonPresence presence, int attempt) {
    final delay = _reader.delayPastHold(attempt);
    if (delay == null) {
      _resolve(ticket, presence, refresh: false);
      return;
    }
    _recheck = Timer(delay, () => _recheckPastHold(ticket, presence, attempt));
  }

  void _show(PersonPresence presence) {
    _shown = presence;
    _controller.add(presence);
  }
}
