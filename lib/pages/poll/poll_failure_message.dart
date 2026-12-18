import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class PollFailureMessage {
  const PollFailureMessage();

  String of(L10n l10n, PollException error) => switch (error) {
    PollNotFound() => l10n.pollUnavailable,
    PollStartFailed() => l10n.pollStartFailed,
    PollVoteFailed() => l10n.pollVoteFailed,
    PollEndFailed() => l10n.pollEndFailed,
  };
}
