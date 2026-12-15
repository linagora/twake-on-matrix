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
  static const _readTimeout = Duration(seconds: 35);

  final Client _client;
  final Duration cacheFor;
  final Duration firstRecheck;
  final Duration maxRecheck;
  final DateTime Function() _now;
  final Random _random;
  final _inFlight = <String, Future<bool>>{};
  final _followUps = <String, Future<bool>>{};
  final _followUpWanted = <String, List<bool Function()>>{};
  final _answers = <String, ({bool isOn, DateTime at})>{};
  DateTime? _heldUntil;

  Future<bool> isOn(
    String userId, {
    bool refresh = false,
    required bool Function() isWanted,
  }) {
    final inFlight = _inFlight[userId];
    if (inFlight != null) {
      return refresh ? _followUp(userId, inFlight, isWanted) : inFlight;
    }
    final cached = refresh ? null : _freshAnswer(userId);
    if (cached != null) return Future.value(cached);
    return _readUnlessHeld(userId);
  }

  Duration recheckDelay(int attempt) {
    final capped = _cappedBackoff(attempt);
    final jitter = _jitter(capped);
    final jittered = capped - jitter;
    final held = _heldUntil?.difference(_now());
    return held != null && held > jittered ? held + jitter : jittered;
  }

  Duration? delayPastHold(int attempt) {
    final held = _heldUntil?.difference(_now());
    if (held == null || held <= Duration.zero) return null;
    return held + _jitter(_cappedBackoff(attempt));
  }

  Duration _cappedBackoff(int attempt) {
    final backoff = firstRecheck * pow(2, min(attempt, 30));
    return backoff > maxRecheck ? maxRecheck : backoff;
  }

  Duration _jitter(Duration backoff) => backoff * (_random.nextDouble() / 2);

  Future<bool> _followUp(
    String userId,
    Future<bool> inFlight,
    bool Function() isWanted,
  ) {
    (_followUpWanted[userId] ??= []).add(isWanted);
    var wanted = const <bool Function()>[];
    return _followUps[userId] ??= inFlight
        .whenComplete(() {
          _followUps.remove(userId);
          wanted = _followUpWanted.remove(userId) ?? const [];
        })
        .then(
          (_) => wanted.any((isWanted) => isWanted())
              ? _readUnlessHeld(userId)
              : Future.value(_lastKnown(userId)),
        );
  }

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
      final Map<String, Object?> value;
      try {
        value = await _client
            .getProfileField(userId, field)
            .timeout(_readTimeout);
      } on TypeError catch (e) {
        Logs().w('Malformed Do not disturb reply', e);
        return _lastKnown(userId);
      }
      return _remember(userId, value[field] == true);
    } on MatrixException catch (e) {
      if (e.error == MatrixError.M_NOT_FOUND ||
          e.error == MatrixError.M_UNRECOGNIZED) {
        return _remember(userId, false);
      }
      if (e.error == MatrixError.M_LIMIT_EXCEEDED) {
        final retryAfterMs = e.retryAfterMs;
        final heldUntil = _now().add(
          retryAfterMs == null
              ? firstRecheck
              : Duration(milliseconds: retryAfterMs),
        );
        final current = _heldUntil;
        if (current == null || heldUntil.isAfter(current)) {
          _heldUntil = heldUntil;
        }
      }
      Logs().w('Failed to read Do not disturb', e);
      return _lastKnown(userId);
    } on Exception catch (e) {
      Logs().w('Failed to read Do not disturb', e);
      return _lastKnown(userId);
    }
  }
}
