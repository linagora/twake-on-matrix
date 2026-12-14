import 'dart:async';

import 'package:matrix/matrix.dart';

class DoNotDisturbReader {
  DoNotDisturbReader(
    this._client, {
    this.cacheFor = const Duration(seconds: 10),
  });

  static const field = 'app.twake.chat.do_not_disturb';

  final Client _client;
  final Duration cacheFor;
  final _inFlight = <String, Future<bool>>{};
  final _followUps = <String, Future<bool>>{};
  final _answers = <String, ({bool isOn, DateTime at})>{};

  Future<bool> isOn(String userId, {bool refresh = false}) {
    final inFlight = _inFlight[userId];
    if (inFlight != null) {
      return refresh ? _followUp(userId, inFlight) : inFlight;
    }
    final cached = refresh ? null : _freshAnswer(userId);
    if (cached != null) return Future.value(cached);
    return _start(userId);
  }

  Future<bool> _start(String userId) {
    final read = _read(userId).whenComplete(() {
      _inFlight.remove(userId);
    });
    return _inFlight[userId] = read;
  }

  Future<bool> _followUp(String userId, Future<bool> inFlight) =>
      _followUps[userId] ??= inFlight.then((_) => _start(userId)).whenComplete(
        () {
          _followUps.remove(userId);
        },
      );

  bool? _freshAnswer(String userId) {
    final answer = _answers[userId];
    if (answer == null) return null;
    return DateTime.now().difference(answer.at) < cacheFor ? answer.isOn : null;
  }

  Future<bool> _read(String userId) async {
    final isOn = await _fetch(userId);
    _answers[userId] = (isOn: isOn, at: DateTime.now());
    return isOn;
  }

  Future<bool> _fetch(String userId) async {
    try {
      final value = await _client.getProfileField(userId, field);
      return value[field] == true;
    } on MatrixException {
      return false;
    } on Exception catch (e) {
      Logs().w('Failed to read Do not disturb', e);
      return false;
    }
  }
}
