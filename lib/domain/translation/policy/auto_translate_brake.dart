import 'dart:collection';

class AutoTranslateBrake {
  AutoTranslateBrake({required DateTime Function() now}) : _now = now;

  static const perMinute = 20;
  static const window = Duration(minutes: 1);
  static const seenCap = 500;

  final DateTime Function() _now;
  final Queue<DateTime> _starts = Queue<DateTime>();
  final LinkedHashSet<String> _seen = LinkedHashSet<String>();
  DateTime? _pausedUntil;

  bool admit(String eventId) {
    if (_seen.contains(eventId)) return false;
    _remember(eventId);
    final now = _now();
    _pruneStarts(now);
    if (_isPaused(now) || _starts.length >= perMinute) return false;
    _starts.addLast(now);
    return true;
  }

  bool get isPaused => _isPaused(_now());

  void pause() {
    final now = _now();
    _pruneStarts(now);
    final from = _starts.isEmpty ? now : _starts.first;
    _pausedUntil = from.add(window);
  }

  void _remember(String eventId) {
    _seen.add(eventId);
    if (_seen.length > seenCap) _seen.remove(_seen.first);
  }

  void _pruneStarts(DateTime now) {
    while (_starts.isNotEmpty && now.difference(_starts.first) >= window) {
      _starts.removeFirst();
    }
  }

  bool _isPaused(DateTime now) {
    final until = _pausedUntil;
    return until != null && now.isBefore(until);
  }
}
