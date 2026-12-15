import 'dart:async';
import 'dart:math';

import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/presence/datasources/own_presence_datasource.dart';
import 'package:twake_chat/data/presence/datasources_impl/do_not_disturb_reader.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_presence_extension.dart';

enum _PublishedField { on, off, unsupported, unknown }

class OwnPresenceDatasourceImpl implements OwnPresenceDatasource {
  OwnPresenceDatasourceImpl(
    this._client, {
    this.firstRetry = const Duration(seconds: 2),
    this.maxAttempts = 3,
    Random? random,
  }) : _random = random ?? Random();

  static const _field = DoNotDisturbReader.field;

  final Client _client;
  final Duration firstRetry;
  final int maxAttempts;
  final Random _random;
  Future<void> _queue = Future.value();
  var _owesPresence = false;

  @override
  Future<void> publishDoNotDisturb() => _serialize(_publishDoNotDisturb);

  @override
  Future<void> publishStatusMessage(String statusMessage) =>
      _serialize(() async {
        await _client.accountDataLoading;
        final userId = _client.userID;
        if (userId == null) return;
        await _client.setPresence(
          userId,
          _client.ownPresenceType,
          statusMsg: statusMessage,
        );
      });

  Future<void> _serialize(Future<void> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _publishDoNotDisturb() async {
    final userId = _client.userID;
    if (userId == null || !_client.isLogged()) return;
    final isOn = _client.allPushNotificationsMuted;
    final published = await _publishedField(userId);
    if (published == _PublishedField.unknown) return;
    if (published == _PublishedField.unsupported) {
      if (isOn) await _writePresence(userId);
      return;
    }
    if ((published == _PublishedField.on) == isOn) {
      if (_owesPresence) await _writePresence(userId);
      return;
    }
    await _writeField(userId, isOn: isOn);
    await _writePresence(userId);
  }

  Future<_PublishedField> _publishedField(String userId) async {
    try {
      final value = await _client.getProfileField(userId, _field);
      return value[_field] == true ? _PublishedField.on : _PublishedField.off;
    } on MatrixException catch (e) {
      if (e.error == MatrixError.M_NOT_FOUND) return _PublishedField.off;
      if (e.error == MatrixError.M_UNRECOGNIZED) {
        return _PublishedField.unsupported;
      }
      Logs().w('Failed to read the own Do not disturb field', e);
      return _PublishedField.unknown;
    } on Exception catch (e) {
      Logs().w('Failed to read the own Do not disturb field', e);
      return _PublishedField.unknown;
    }
  }

  Future<void> _writeField(String userId, {required bool isOn}) async {
    try {
      if (isOn) {
        await _client.setProfileField(userId, _field, {_field: true});
      } else {
        await _client.deleteProfileField(userId, _field);
      }
    } on Exception catch (e) {
      Logs().w('Failed to publish the Do not disturb profile field', e);
    }
  }

  Future<void> _writePresence(String userId) async {
    _owesPresence = true;
    for (var attempt = 1; _client.isLogged(); attempt++) {
      int? retryAfterMs;
      try {
        final current = await _client.getPresence(userId);
        await _client.setPresence(
          userId,
          _client.ownPresenceType,
          statusMsg: current.statusMsg,
        );
        _owesPresence = false;
        return;
      } on MatrixException catch (e) {
        Logs().w('Failed to publish the presence of Do not disturb', e);
        if (e.error == MatrixError.M_UNKNOWN_TOKEN) return;
        retryAfterMs = e.retryAfterMs;
      } on Exception catch (e) {
        Logs().w('Failed to publish the presence of Do not disturb', e);
      }
      if (attempt >= maxAttempts) return;
      await Future<void>.delayed(_retryDelay(attempt, retryAfterMs));
    }
  }

  Duration _retryDelay(int attempt, int? retryAfterMs) {
    if (retryAfterMs != null) return Duration(milliseconds: retryAfterMs);
    final backoff = firstRetry * pow(2, attempt - 1);
    return backoff * (1 - _random.nextDouble() / 2);
  }
}
