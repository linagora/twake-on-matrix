import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';

extension RoomCallExtension on Room {
  /// D15: an in-app call needs a call token service and the right to write
  /// the call membership.
  bool canJoinInAppCall(String? tokenServiceUrl) =>
      tokenServiceUrl != null && canChangeStateEvent(CallEventTypes.callMember);
}
