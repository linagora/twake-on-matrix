import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/schedule/scheduled_message_error_text.dart';

void main() {
  late L10n l10n;

  setUp(() async {
    l10n = await L10n.delegate.load(const Locale('en'));
  });

  test('says when the time is in the past', () {
    expect(
      const ScheduledMessageErrorText().of(
        l10n,
        const ScheduledMessageTimeInPast(),
      ),
      l10n.scheduleErrorTimeInPast,
    );
  });

  test('says the delay is too long when the server names no maximum', () {
    expect(
      const ScheduledMessageErrorText().of(
        l10n,
        const ScheduledMessageDelayTooLong(),
      ),
      l10n.scheduleErrorDelayTooLong,
    );
  });

  test('names the longest delay in its non-zero parts', () {
    const text = ScheduledMessageErrorText();
    String of(Duration maxDelay) =>
        text.of(l10n, ScheduledMessageDelayTooLong(maxDelay: maxDelay));

    expect(
      of(const Duration(days: 7)),
      'That time is too far away: 168 hr at most',
    );
    expect(
      of(const Duration(hours: 1, seconds: 5)),
      'That time is too far away: 1 hr 5 sec at most',
    );
    expect(
      of(const Duration(minutes: 90)),
      'That time is too far away: 1 hr 30 min at most',
    );
    expect(of(Duration.zero), 'That time is too far away: 0 sec at most');
  });

  test('says when too many messages are scheduled', () {
    expect(
      const ScheduledMessageErrorText().of(
        l10n,
        const ScheduledMessageLimitReached(),
      ),
      l10n.scheduleErrorLimitReached,
    );
  });

  test('says when the text is too long, the room encrypted or the server '
      'unsupported', () {
    const text = ScheduledMessageErrorText();

    expect(
      text.of(l10n, const ScheduledMessageTextTooLong()),
      l10n.scheduleErrorTextTooLong,
    );
    expect(
      text.of(l10n, const ScheduledMessageRoomEncrypted()),
      l10n.scheduleErrorEncrypted,
    );
    expect(
      text.of(l10n, const ScheduledMessagesUnsupported()),
      l10n.scheduleErrorUnsupported,
    );
  });

  test('falls back to a generic message for every other failure', () {
    const text = ScheduledMessageErrorText();
    final others = <ScheduledMessageException>[
      const ScheduledMessageRequestFailed(),
      const ScheduledMessageRoomNotFound(),
      const ScheduledMessageTextEmpty(),
      const ScheduledMessageCommandNotSupported(),
      const ScheduledMessageThreadNotSupported(),
      const ScheduledMessageNotFound(),
    ];

    for (final error in others) {
      expect(text.of(l10n, error), l10n.scheduleErrorGeneric);
    }
  });

  test('an action on a scheduled message says it is already gone or that the '
      'action failed, and the rest as when scheduling', () {
    const text = ScheduledMessageErrorText();

    expect(
      text.ofAction(l10n, const ScheduledMessageNotFound()),
      l10n.scheduledAlreadyGone,
    );
    expect(
      text.ofAction(l10n, const ScheduledMessageRequestFailed()),
      l10n.scheduledActionFailed,
    );
    expect(
      text.ofAction(l10n, const ScheduledMessageLimitReached()),
      l10n.scheduleErrorLimitReached,
    );
    expect(
      text.ofAction(l10n, const ScheduledMessageRoomNotFound()),
      l10n.scheduleErrorGeneric,
    );
  });
}
