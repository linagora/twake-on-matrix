import 'package:matrix/matrix.dart';

abstract interface class ThreadRoomSource {
  Future<Event?> loadRoot();

  Stream<List<Event>> get liveEvents;

  Stream<Event> get redactions;

  Stream<String> get sessionKeys;

  Future<Event?> decrypt(Event reply);

  void rememberReply(Event reply);
}
