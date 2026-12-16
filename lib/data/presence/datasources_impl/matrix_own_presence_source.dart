import 'dart:async';
import 'dart:math';

import 'package:async/async.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/presence/datasources_impl/do_not_disturb_reader.dart';
import 'package:twake_chat/domain/presence/sources/do_not_disturb_publish_source.dart';
import 'package:twake_chat/domain/presence/sources/status_message_publish_source.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_presence_extension.dart';
import 'package:twake_chat/utils/offline_failure.dart';

enum _PublishedField { on, off, unsupported, unknown }

class MatrixOwnPresenceSource
    implements DoNotDisturbPublishSource, StatusMessagePublishSource {
  MatrixOwnPresenceSource(this._client, this._random);

  static const _field = DoNotDisturbReader.field;
  static const _firstRetry = Duration(seconds: 2);
  static const _maxAttempts = 3;
  static const _maxServerDelay = Duration(seconds: 30);
  static const _requestTimeout = Duration(seconds: 35);
  static final _queues = Expando<Future<void>>();

  final Client _client;
  final Random _random;
  var _owesPresence = false;

  @override
  Stream<void> watchDoNotDisturbRule() => StreamGroup.merge([
    Stream.fromFuture(_client.accountDataLoading ?? Future.value()),
    _client.onAccountData.stream.where(
      (event) => event.type == EventTypes.PushRules,
    ),
  ]);

  @override
  Future<void> publishDoNotDisturb() => _serialize(_publishDoNotDisturb);

  @override
  Future<void> publishStatusMessage(String statusMessage) =>
      _serialize(() async {
        await _client.accountDataLoading;
        final userId = _client.userID;
        if (userId == null || !_client.isLogged()) return;
        await _client
            .setPresence(
              userId,
              _client.ownPresenceType,
              statusMsg: statusMessage,
            )
            .timeout(_requestTimeout);
      });

  Future<void> _serialize(Future<void> Function() action) {
    final result = (_queues[_client] ?? Future<void>.value()).then(
      (_) => action(),
    );
    _queues[_client] = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _publishDoNotDisturb() async {
    final userId = _publishableUserId();
    if (userId == null) return;
    final published = await _publishedField(userId);
    if (!_client.isLogged()) return;
    final isOn = _client.allPushNotificationsMuted;
    final presenceNeeded = _presenceNeeded(published, isOn: isOn);
    final differs = _fieldDiffers(published, isOn: isOn);
    if (differs && await _writeFieldAndCheckRule(userId, isOn: isOn)) {
      _owesPresence = _owesPresence || presenceNeeded;
      return _publishDoNotDisturb();
    }
    if (presenceNeeded) await _writePresence(userId);
  }

  String? _publishableUserId() {
    final ready = _client.isLogged() && _client.globalPushRules != null;
    return ready ? _client.userID : null;
  }

  Future<bool> _writeFieldAndCheckRule(
    String userId, {
    required bool isOn,
  }) async {
    await _writeField(userId, isOn: isOn);
    return _client.isLogged() && _client.allPushNotificationsMuted != isOn;
  }

  bool _fieldDiffers(_PublishedField published, {required bool isOn}) =>
      switch (published) {
        _PublishedField.on => !isOn,
        _PublishedField.off => isOn,
        _PublishedField.unsupported || _PublishedField.unknown => false,
      };

  bool _presenceNeeded(_PublishedField published, {required bool isOn}) =>
      switch (published) {
        _PublishedField.unknown => false,
        _PublishedField.unsupported => isOn,
        _PublishedField.on || _PublishedField.off =>
          _owesPresence || _fieldDiffers(published, isOn: isOn),
      };

  Future<_PublishedField> _publishedField(String userId) async {
    try {
      final value = await _client
          .getProfileField(userId, _field)
          .timeout(_requestTimeout);
      return value[_field] == true ? _PublishedField.on : _PublishedField.off;
    } on MatrixException catch (e) {
      if (e.error == MatrixError.M_NOT_FOUND) return _PublishedField.off;
      if (e.error == MatrixError.M_UNRECOGNIZED) {
        return _PublishedField.unsupported;
      }
      Logs().w('Failed to read the own Do not disturb field', e);
      return _PublishedField.unknown;
    } on TypeError catch (e) {
      Logs().w('Malformed own Do not disturb field reply', e);
      return _PublishedField.unknown;
    } on Exception catch (e) {
      Logs().w('Failed to read the own Do not disturb field', e);
      return _PublishedField.unknown;
    }
  }

  Future<void> _writeField(String userId, {required bool isOn}) async {
    try {
      if (isOn) {
        await _client
            .setProfileField(userId, _field, {_field: true})
            .timeout(_requestTimeout);
      } else {
        await _client
            .deleteProfileField(userId, _field)
            .timeout(_requestTimeout);
      }
    } on TypeError catch (e) {
      Logs().w('Malformed Do not disturb profile field reply', e);
    } on Exception catch (e) {
      Logs().w('Failed to publish the Do not disturb profile field', e);
    }
  }

  Future<void> _writePresence(String userId) async {
    _owesPresence = true;
    for (var attempt = 1; _client.isLogged(); attempt++) {
      final failure = await _tryWritePresence(userId, attempt);
      if (failure == null || attempt >= _maxAttempts) return;
      await Future<void>.delayed(_retryDelay(attempt, failure.retryAfterMs));
    }
  }

  Future<({int? retryAfterMs})?> _tryWritePresence(
    String userId,
    int attempt,
  ) async {
    try {
      await _copyPresence(userId);
      return null;
    } on MatrixException catch (e) {
      _logPresenceFailure(attempt, e);
      if (e.error == MatrixError.M_UNKNOWN_TOKEN) return null;
      return (retryAfterMs: e.retryAfterMs);
    } on Exception catch (e) {
      _logPresenceFailure(attempt, e);
      return (retryAfterMs: null);
    }
  }

  Future<void> _copyPresence(String userId) async {
    final GetPresenceResponse current;
    try {
      current = await _client.getPresence(userId).timeout(_requestTimeout);
    } on TypeError catch (e) {
      Logs().w('Malformed own presence reply', e);
      return;
    }
    if (!_client.isLogged()) return;
    await _client
        .setPresence(
          userId,
          _client.ownPresenceType,
          statusMsg: current.statusMsg,
        )
        .timeout(_requestTimeout);
    _owesPresence = false;
  }

  void _logPresenceFailure(int attempt, Exception e) {
    const title = 'Failed to publish the presence of Do not disturb';
    if (attempt == 1 && !_isExpectedFailure(e)) {
      Logs().e(title, e);
    } else {
      Logs().w(title, e);
    }
  }

  bool _isExpectedFailure(Exception e) => switch (e) {
    MatrixException(
      error: MatrixError.M_UNKNOWN_TOKEN || MatrixError.M_LIMIT_EXCEEDED,
    ) =>
      true,
    _ => isOfflineFailure(e),
  };

  Duration _retryDelay(int attempt, int? retryAfterMs) {
    if (retryAfterMs != null) {
      final serverDelay = Duration(milliseconds: retryAfterMs);
      return serverDelay > _maxServerDelay ? _maxServerDelay : serverDelay;
    }
    final backoff = _firstRetry * pow(2, attempt - 1);
    return backoff * (1 - _random.nextDouble() / 2);
  }
}
