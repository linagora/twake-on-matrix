import 'dart:async';

import 'package:twake_chat/domain/saved_messages/entities/saved_message_ref.dart';

class SavedMessagesSessions {
  final Expando<SavedMessagesSession> _sessions = Expando();

  SavedMessagesSession of(Object account) =>
      _sessions[account] ??= SavedMessagesSession();
}

class SavedMessagesSession {
  Future<void> _last = Future.value();

  List<SavedMessageRef>? _held;

  StreamSubscription<void>? _syncs;

  bool _isServerUnread = false;

  final StreamController<void> _changes = StreamController.broadcast(
    sync: true,
  );

  Stream<void> get changes => _changes.stream;

  List<SavedMessageRef>? get held => _held;

  bool get isServerUnread => _isServerUnread;

  void markServerUnread() => _isServerUnread = true;

  Future<T> serialize<T>(Future<T> Function() task) {
    final run = _last.then((_) => task());
    _last = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  void hold(
    List<SavedMessageRef> refs, {
    required Stream<void> syncs,
    required void Function() onSync,
  }) {
    _held = refs;
    _isServerUnread = false;
    _syncs ??= syncs.listen((_) => onSync());
    _changes.add(null);
  }

  void release() {
    _held = null;
    _isServerUnread = false;
    unawaited(_syncs?.cancel());
    _syncs = null;
    _changes.add(null);
  }
}
