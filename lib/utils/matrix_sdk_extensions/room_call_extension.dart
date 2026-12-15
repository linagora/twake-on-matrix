import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';

extension RoomCallExtension on Room {
  bool canJoinInAppCall(String? tokenServiceUrl) =>
      tokenServiceUrl != null && canChangeStateEvent(CallEventTypes.callMember);
}
