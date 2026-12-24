import 'package:flutter/widgets.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';

extension TaskEventExtension on Event {
  bool get canBecomeTask =>
      canCopyLink &&
      type != EventTypes.Encrypted &&
      messageType != MessageTypes.BadEncrypted &&
      messageType != MessageTypes.Notice;

  String taskText(BuildContext context, Timeline timeline) =>
      type == EventTypes.Message
      ? getDisplayEventWithoutEditEvent(timeline).bodyWithoutReplyFallback
      : getSelectedEventString(context, timeline);
}
