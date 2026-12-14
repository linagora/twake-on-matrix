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

  test('says when the delay is too long, with or without a maximum', () {
    const text = ScheduledMessageErrorText();

    expect(
      text.of(l10n, const ScheduledMessageDelayTooLong()),
      l10n.scheduleErrorDelayTooLong,
    );
    expect(
      text.of(
        l10n,
        const ScheduledMessageDelayTooLong(maxDelay: Duration(days: 7)),
      ),
      l10n.scheduleErrorDelayTooLong,
    );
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
}
