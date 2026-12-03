import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/chat/events/message_content.dart';
import 'package:twake_chat/pages/poll/poll_send_state.dart';

void main() {
  test('maps every event status to a poll send state', () {
    expect(
      {
        for (final status in EventStatus.values)
          status: MessageContent.pollSendStateOf(status),
      },
      {
        EventStatus.error: PollSendState.failed,
        EventStatus.sending: PollSendState.sending,
        EventStatus.sent: PollSendState.sent,
        EventStatus.synced: PollSendState.sent,
      },
    );
  });
}
