import 'dart:async';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/presence/datasources/presence_datasource.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';

class PresenceDatasourceImpl implements PresenceDatasource {
  const PresenceDatasourceImpl(this._client);

  static const _doNotDisturbField = 'app.twake.chat.do_not_disturb';

  final Client? _client;

  @override
  Stream<PersonPresence?> watchPresence(
    String userId, {
    required bool readFromServer,
  }) {
    final client = _client;
    if (client == null) return Stream.value(null);
    StreamSubscription<CachedPresence>? changes;
    late final StreamController<PersonPresence?> controller;
    controller = StreamController<PersonPresence?>(
      onListen: () {
        var hasChanged = false;
        final emitter = _DoNotDisturbAwareEmitter(client, userId, controller);
        void addRead(CachedPresence presence) {
          if (!hasChanged) emitter.add(presence);
        }

        // Listen before reading: a change that lands during the reads wins
        changes = client.onPresenceChanged.stream
            .where((presence) => presence.userid == userId)
            .listen((presence) {
              hasChanged = true;
              emitter.add(presence);
            });
        _read(
          client,
          userId,
          addRead,
          readFromServer: readFromServer,
        ).catchError(controller.addError);
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<void> publishDoNotDisturb({required bool isOn}) async {
    final client = _client;
    final userId = client?.userID;
    if (client == null || userId == null) return;
    await _writeDoNotDisturbField(client, userId, isOn: isOn);
    await _writePresence(client, userId, isOn: isOn);
  }

  static Future<void> _writePresence(
    Client client,
    String userId, {
    required bool isOn,
  }) async {
    try {
      final current = await client.getPresence(userId);
      await client.setPresence(
        userId,
        isOn ? PresenceType.unavailable : PresenceType.online,
        statusMsg: current.statusMsg,
      );
    } on Exception catch (e) {
      Logs().w('Failed to publish the presence of Do not disturb', e);
    }
  }

  static Future<void> _writeDoNotDisturbField(
    Client client,
    String userId, {
    required bool isOn,
  }) async {
    try {
      if (isOn) {
        await client.setProfileField(userId, _doNotDisturbField, {
          _doNotDisturbField: true,
        });
      } else {
        await client.deleteProfileField(userId, _doNotDisturbField);
      }
    } on Exception catch (e) {
      Logs().w('Failed to publish the Do not disturb profile field', e);
    }
  }

  /// The cached presence at once when known, then the server's.
  static Future<void> _read(
    Client client,
    String userId,
    void Function(CachedPresence) add, {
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
      Logs().w('Failed to read the presence of $userId', e);
      if (!isKnown) add(cached);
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
  _DoNotDisturbAwareEmitter(this._client, this._userId, this._controller);

  final Client _client;
  final String _userId;
  final StreamController<PersonPresence?> _controller;
  int _ticket = 0;
  PersonPresence? _shown;

  void add(CachedPresence cached) {
    final ticket = ++_ticket;
    final presence = PresenceDatasourceImpl.toPersonPresence(cached);
    final isAway = presence.status == PresenceStatus.away;
    if (!isAway || _shown?.status != PresenceStatus.doNotDisturb) {
      _show(presence);
    }
    if (!isAway) return;
    unawaited(
      _isDoNotDisturb()
          .then((isOn) {
            if (ticket != _ticket) return;
            final next = isOn
                ? presence.copyWith(status: PresenceStatus.doNotDisturb)
                : presence;
            if (next != _shown) _show(next);
          })
          .catchError(_controller.addError),
    );
  }

  void _show(PersonPresence presence) {
    _shown = presence;
    _controller.add(presence);
  }

  Future<bool> _isDoNotDisturb() async {
    const field = PresenceDatasourceImpl._doNotDisturbField;
    try {
      final value = await _client.getProfileField(_userId, field);
      return value[field] == true;
    } on MatrixException {
      return false;
    } on Exception catch (e) {
      Logs().w('Failed to read Do not disturb', e);
      return false;
    }
  }
}
