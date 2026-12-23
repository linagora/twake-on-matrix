import 'dart:async';
import 'dart:math';

import 'package:async/async.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/presence/datasources/own_status_datasource.dart';
import 'package:twake_chat/data/presence/datasources_impl/do_not_disturb_reader.dart';
import 'package:twake_chat/data/presence/datasources_impl/status_preset_store.dart';
import 'package:twake_chat/data/presence/extensions/loggable_exception_extension.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/exceptions/own_status_exception.dart';
import 'package:twake_chat/domain/presence/sources/do_not_disturb_publish_source.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_presence_extension.dart';
import 'package:twake_chat/utils/offline_failure.dart';

enum _PublishedField { on, off, unsupported, unknown }

class MatrixOwnPresenceSource
    implements DoNotDisturbPublishSource, OwnStatusDatasource {
  MatrixOwnPresenceSource(this._client, this._random, this._presets);

  static const _field = DoNotDisturbReader.field;
  static const _firstRetry = Duration(seconds: 2);
  static const _maxAttempts = 3;
  static const _maxServerDelay = Duration(seconds: 30);
  static const _requestTimeout = Duration(seconds: 35);
  static const _syncsUntilOneAskedAfterTheWrite = 2;
  static final _queues = Expando<Future<void>>();
  static final _statusWrites = Expando<_StatusWrite>();

  final Client _client;
  final Random _random;
  final StatusPresetStore _presets;
  var _owesPresence = false;
  _WrittenRule? _writtenRule;
  final _writtenRuleChanges = StreamController<void>.broadcast();

  @override
  Stream<void> watchDoNotDisturbRule() => StreamGroup.merge([
    Stream.fromFuture(_client.accountDataLoading ?? Future.value()),
    _pushRuleChanges(),
  ]);

  Stream<void> _pushRuleChanges() => _client.onAccountData.stream.where(
    (event) => event.type == EventTypes.PushRules,
  );

  @override
  Future<void> publishDoNotDisturb() => _serialize(_publishDoNotDisturb);

  @override
  bool get isDoNotDisturbOn {
    final written = _writtenRule;
    return written != null && written.userId == _client.userID
        ? written.isOn
        : _client.allPushNotificationsMuted;
  }

  void _keepUntilLaterSync(_WrittenRule written) {
    _setWrittenRule(written);
    _client.onSync.stream
        .where((sync) => sync.nextBatch.isNotEmpty)
        .take(_syncsUntilOneAskedAfterTheWrite)
        .listen(null, onDone: () => _dropWrittenRule(written));
  }

  void _dropWrittenRule(_WrittenRule written) {
    if (!identical(_writtenRule, written)) return;
    _setWrittenRule(null);
  }

  void _setWrittenRule(_WrittenRule? written) {
    _writtenRule = written;
    _writtenRuleChanges.add(null);
  }

  @override
  Stream<bool> watchDoNotDisturb() => StreamGroup.merge([
    Stream.fromFuture(
      (_client.accountDataLoading ?? Future.value()).timeout(_requestTimeout),
    ),
    _pushRuleChanges(),
    _writtenRuleChanges.stream,
  ]).map((_) => isDoNotDisturbOn).distinct();

  @override
  Stream<void> watchOwnStatusChanges() => StreamGroup.merge([
    watchDoNotDisturbRule().skip(1),
    _writtenRuleChanges.stream,
    _client.onPresenceChanged.stream.where(
      (presence) => presence.userid == _client.userID,
    ),
  ]);

  @override
  Future<String?> readStatusMessage() async {
    final userId = _client.userID;
    if (userId == null) {
      throw const OwnStatusReadException(NoActiveClientException());
    }
    try {
      await _client.accountDataLoading?.timeout(_requestTimeout);
      final presence = await _client
          .getPresence(userId)
          .timeout(_requestTimeout);
      final message = presence.statusMsg;
      return message == null || message.trim().isEmpty ? null : message;
    } on MatrixException catch (e) {
      if (e.error == MatrixError.M_NOT_FOUND) return null;
      Logs().w('Failed to read the own status', e);
      throw OwnStatusReadException(e);
    } on Exception catch (e) {
      Logs().w('Failed to read the own status', e.withoutReplyText);
      throw OwnStatusReadException(e);
    }
  }

  @override
  Future<void> setDoNotDisturb(bool isOn) => _serialize(() async {
    final userId = _client.userID;
    try {
      await _client.setMuteAllPushNotifications(isOn).timeout(_requestTimeout);
      _keepUntilLaterSync(_WrittenRule(userId, isOn: isOn));
    } on Exception catch (e) {
      Logs().w('Failed to change the Do not disturb rule', e);
      throw DoNotDisturbRuleException(e);
    }
  });

  @override
  Future<OwnStatusPublishResult> publishStatus(OwnStatus status) {
    _statusWrites[_client]?.supersede();
    final write = _statusWrites[_client] = _StatusWrite();
    return _serialize(() => _writeStatus(write, status));
  }

  Future<OwnStatusPublishResult> _writeStatus(
    _StatusWrite write,
    OwnStatus status,
  ) async {
    for (var attempt = 1; !write.isSuperseded; attempt++) {
      final userId = _client.userID;
      if (userId == null || !_client.isLogged()) break;
      try {
        await _client
            .setPresence(
              userId,
              status.preset.presenceTypeWhen(isMuted: isDoNotDisturbOn),
              statusMsg: status.message ?? '',
            )
            .timeout(_requestTimeout);
        return const OwnStatusPublishResult.sent();
      } on Exception catch (e) {
        if (write.isSuperseded || !_client.isLogged()) break;
        final delay = _rateLimitDelay(e, attempt);
        if (delay == null) throw _publishFailure(e);
        await write.wait(delay);
      }
    }
    return const OwnStatusPublishResult.dropped();
  }

  Duration? _rateLimitDelay(Exception e, int attempt) {
    if (e is! MatrixException || attempt >= _maxAttempts) return null;
    if (e.error != MatrixError.M_LIMIT_EXCEEDED) return null;
    return _retryDelay(attempt, e.retryAfterMs);
  }

  OwnStatusPublishException _publishFailure(Exception e) {
    Logs().w('Failed to publish the own status', e.withoutReplyText);
    return OwnStatusPublishException(e);
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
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
    final type = await _client.readOwnPresenceType(_presets);
    if (!_client.isLogged()) return;
    await _client
        .setPresence(userId, type, statusMsg: current.statusMsg)
        .timeout(_requestTimeout);
    _owesPresence = false;
  }

  void _logPresenceFailure(int attempt, Exception e) {
    const title = 'Failed to publish the presence of Do not disturb';
    if (attempt == 1 && !_isExpectedFailure(e)) {
      Logs().e(title, e.withoutReplyText);
    } else {
      Logs().w(title, e.withoutReplyText);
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

class _WrittenRule {
  _WrittenRule(this.userId, {required this.isOn});

  final String? userId;
  final bool isOn;
}

class _StatusWrite {
  final _superseded = Completer<void>();

  bool get isSuperseded => _superseded.isCompleted;

  void supersede() {
    if (!isSuperseded) _superseded.complete();
  }

  Future<void> wait(Duration delay) =>
      Future.any([Future<void>.delayed(delay), _superseded.future]);
}
