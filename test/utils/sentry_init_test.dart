import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:twake_chat/utils/sentry_init.dart';

void main() {
  test('a transient error is not sent to Sentry', () async {
    final event = SentryEvent(throwable: const SocketException('offline'));

    expect(await sentryBeforeSend(event, Hint()), isNull);
  });

  test('another error is sent to Sentry', () async {
    final event = SentryEvent(throwable: StateError('bug'));

    expect(await sentryBeforeSend(event, Hint()), same(event));
  });

  test('an event without a thrown object is sent to Sentry', () async {
    final event = SentryEvent();

    expect(await sentryBeforeSend(event, Hint()), same(event));
  });
}
