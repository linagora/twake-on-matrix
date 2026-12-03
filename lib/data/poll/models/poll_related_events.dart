import 'package:matrix/matrix.dart';

class PollRelatedEvents {
  final _byId = <String, Event>{};
  final _redactedIds = <String>{};
  final _keptSinceLoadStart = <String>{};

  Iterable<Event> get values => _byId.values;

  void startLoad() => _keptSinceLoadStart.clear();

  void dropAbsentFrom(Set<String> loadedIds) => _byId.removeWhere(
    (id, event) =>
        event.status.isSynced &&
        !loadedIds.contains(id) &&
        !_keptSinceLoadStart.contains(id),
  );

  void addLoaded(Iterable<Event> events) {
    for (final event in events) {
      if (event.redacted) remove(event.eventId);
      if (_redactedIds.contains(event.eventId)) continue;
      _byId.putIfAbsent(event.eventId, () => event);
    }
  }

  void keep(Event event) {
    final transactionId = event.unsigned?['transaction_id'];
    if (transactionId is String) _byId.remove(transactionId);
    if (_redactedIds.contains(event.eventId)) return;
    if (event.status.isError) {
      _byId.remove(event.eventId);
      return;
    }
    _byId[event.eventId] = event;
    _keptSinceLoadStart.add(event.eventId);
  }

  bool remove(String? eventId) {
    if (eventId == null) return false;
    _redactedIds.add(eventId);
    return _byId.remove(eventId) != null;
  }

  List<Event> get stillEncrypted => [
    for (final event in _byId.values)
      if (event.type == EventTypes.Encrypted) event,
  ];

  List<Event> encryptedWith(String sessionId) => [
    for (final event in stillEncrypted)
      if (event.content['session_id'] == sessionId) event,
  ];

  bool replaceDecrypted(Iterable<Event> events) {
    var changed = false;
    for (final event in events) {
      if (event.type == EventTypes.Encrypted) continue;
      if (!_byId.containsKey(event.eventId)) continue;
      _byId[event.eventId] = event;
      changed = true;
    }
    return changed;
  }
}
