import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/archived_rooms/sources/archived_rooms_sessions.dart';

part 'archived_rooms_sessions.provider.g.dart';

@Riverpod(keepAlive: true)
ArchivedRoomsSessions archivedRoomsSessions(Ref ref) => ArchivedRoomsSessions();
