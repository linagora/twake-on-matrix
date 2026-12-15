import 'dart:async';
import 'dart:math';

import 'package:matrix/matrix.dart';

class DoNotDisturbReader {
  DoNotDisturbReader(
    this._client, {
    this.cacheFor = const Duration(seconds: 10),
    this.firstRecheck = const Duration(seconds: 30),
    this.maxRecheck = const Duration(minutes: 5),
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random();

  static const field = 'app.twake.chat.do_not_disturb';

  final Client _client;
  final Duration cacheFor;
  final Duration firstRecheck;
  final Duration maxRecheck;
  final DateTime Function() _now;
  final Random _random;
  final _inFlight = <String, Future<bool>>{};
  final _followUps = <String, Future<bool>>{};
  final _answers = <String, ({bool isOn, DateTime at})>{};
  DateTime? _heldUntil;

  Future<bool> isOn(String userId, {bool refresh = false}) {
    final inFlight = _inFlight[userId];
    if (inFlight != null) {
      return refresh ? _followUp(userId, inFlight) : inFlight;
    }
    final cached = refresh ? null : _freshAnswer(userId);
    if (cached != null) return Future.value(cached);
    return _readUnlessHeld(userId);
  }

  Duration recheckDelay(int attempt) {
    final backoff = firstRecheck * pow(2, min(attempt, 30));
    final capped = backoff > maxRecheck ? maxRecheck : backoff;
    final jittered = capped * (1 - _random.nextDouble() / 2);
    final held = _heldUntil?.difference(_now());
    return held != null && held > jittered ? held : jittered;
  }

  Future<bool> _followUp(String userId, Future<bool> inFlight) =>
      _followUps[userId] ??= inFlight
          .whenComplete(() {
            _followUps.remove(userId);
          })
          .then((_) => _readUnlessHeld(userId));

  Future<bool> _readUnlessHeld(String userId) {
    final heldUntil = _heldUntil;
    if (heldUntil != null && _now().isBefore(heldUntil)) {
      return Future.value(_lastKnown(userId));
    }
    final read = _read(userId).whenComplete(() {
      _inFlight.remove(userId);
    });
    return _inFlight[userId] = read;
  }

  bool? _freshAnswer(String userId) {
    final answer = _answers[userId];
    if (answer == null) return null;
    return _now().difference(answer.at) < cacheFor ? answer.isOn : null;
  }

  bool _lastKnown(String userId) => _answers[userId]?.isOn ?? false;

  bool _remember(String userId, bool isOn) {
    _answers[userId] = (isOn: isOn, at: _now());
    return isOn;
  }

  Future<bool> _read(String userId) async {
    try {
      final value = await _client.getProfileField(userId, field);
      return _remember(userId, value[field] == true);
    } on MatrixException catch (e) {
      if (e.error == MatrixError.M_NOT_FOUND ||
          e.error == MatrixError.M_UNRECOGNIZED) {
        return _remember(userId, false);
      }
      if (e.error == MatrixError.M_LIMIT_EXCEEDED) {
        final retryAfterMs = e.retryAfterMs;
        _heldUntil = _now().add(
          retryAfterMs == null
              ? firstRecheck
              : Duration(milliseconds: retryAfterMs),
        );
      }
      Logs().w('Failed to read Do not disturb', e);
      return _lastKnown(userId);
    } on Exception catch (e) {
      Logs().w('Failed to read Do not disturb', e);
      return _lastKnown(userId);
    }
  }
}
