import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/thread/datasources/thread_room_source.dart';
import 'package:twake_chat/data/thread/datasources_impl/thread_room_source_impl.dart';
import 'package:twake_chat/domain/model/thread/thread_ref.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';

part 'thread_room_source.provider.g.dart';

@riverpod
ThreadRoomSource threadRoomSource(Ref ref, ThreadRef thread) {
  final room = ref.watch(matrixClientProvider).getRoomById(thread.roomId);
  if (room == null) {
    throw StateError('The active account has no room ${thread.roomId}');
  }
  return ThreadRoomSourceImpl(room, thread.rootEventId);
}
