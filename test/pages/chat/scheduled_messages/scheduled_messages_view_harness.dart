import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/providers/scheduled_messages_clock_provider.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/scheduled_messages_view.dart';

import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';

const roomId = '!room:example.org';

final now = DateTime(2026, 6, 15, 12);

final tomorrow = DateTime(2026, 6, 16, 10);

ScheduledMessage scheduledMessage(String id, {DateTime? sendAt}) =>
    ScheduledMessage(
      id: id,
      roomId: roomId,
      text: 'text $id',
      sendAt: sendAt ?? tomorrow,
      content: const {},
    );

bool _alwaysActive() => true;

class ScheduledViewSetup {
  const ScheduledViewSetup({
    this.isEncrypted = false,
    this.isActiveAccount = _alwaysActive,
    this.otherAccountSource,
  });

  final bool isEncrypted;
  final bool Function() isActiveAccount;
  final FakeScheduledMessageSource? otherAccountSource;
}

Future<void> pumpView(
  WidgetTester tester,
  FakeScheduledMessageSource source, {
  ScheduledViewSetup setup = const ScheduledViewSetup(),
  bool settle = true,
}) async {
  final ScheduledViewSetup(
    :isEncrypted,
    :isActiveAccount,
    :otherAccountSource,
  ) = setup;
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        scheduledMessagesClockProvider.overrideWithValue(() => now),
        scheduledMessageSourceProvider.overrideWith(
          (_) => isActiveAccount()
              ? source
              : otherAccountSource ?? (throw const NoActiveClientException()),
        ),
      ],
      child: MaterialApp(
        navigatorKey: navigator,
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: const Scaffold(),
      ),
    ),
  );
  unawaited(
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => ScheduledMessagesView(
          roomId: roomId,
          isEncrypted: () => isEncrypted,
          isActiveAccount: isActiveAccount,
        ),
      ),
    ),
  );
  await tester.pump();
  settle ? await tester.pumpAndSettle() : await tester.pump();
}
