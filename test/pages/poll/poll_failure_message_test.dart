import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/poll/entities/poll_ref.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/poll/poll_failure_message.dart';

const _ref = PollRef(roomId: '!room:example.com', pollEventId: r'$poll');

void main() {
  final l10n = lookupL10n(const Locale('en'));
  const message = PollFailureMessage();

  test('names what failed for each poll failure', () {
    expect(message.of(l10n, const PollNotFound(_ref)), l10n.pollUnavailable);
    expect(
      message.of(l10n, const PollStartFailed('!room:example.com')),
      l10n.pollStartFailed,
    );
    expect(message.of(l10n, const PollVoteFailed(_ref)), l10n.pollVoteFailed);
    expect(message.of(l10n, const PollEndFailed(_ref)), l10n.pollEndFailed);
  });
}
