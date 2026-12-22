import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';

part 'room_send_queue_service_provider.g.dart';

@Riverpod(keepAlive: true)
RoomSendQueueService roomSendQueueService(Ref ref) => RoomSendQueueService();
