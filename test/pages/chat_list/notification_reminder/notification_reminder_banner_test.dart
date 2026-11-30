import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/notifications/repositories/notification_reminder_repository_impl.provider.dart';
import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/notification_reminder/notification_reminder_banner.dart';

import '../../../domain/notifications/fake_notification_reminder_repository.dart';

void main() {
  late FakeNotificationReminderRepository repository;

  Future<void> pumpBanner(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          notificationReminderRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(body: NotificationReminderBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final banner = find.text('Notifications are turned off');

  testWidgets('build_whenNotificationsAreDenied_showsTheReminder', (
    tester,
  ) async {
    repository = FakeNotificationReminderRepository();

    await pumpBanner(tester);

    expect(banner, findsOneWidget);
    expect(find.text('Turn on'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
  });

  testWidgets('build_whenNotificationsAreGranted_showsNothing', (tester) async {
    repository = FakeNotificationReminderRepository(
      currentPermission: NotificationPermission.granted,
    );

    await pumpBanner(tester);

    expect(banner, findsNothing);
  });

  testWidgets('build_whenDismissedRecently_showsNothing', (tester) async {
    repository = FakeNotificationReminderRepository(
      storedDismissedAt: DateTime.now().subtract(const Duration(days: 1)),
    );

    await pumpBanner(tester);

    expect(banner, findsNothing);
  });

  testWidgets('tapNotNow_always_hidesTheReminderAndKeepsTheDate', (
    tester,
  ) async {
    repository = FakeNotificationReminderRepository();
    await pumpBanner(tester);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(banner, findsNothing);
    expect(repository.storedDismissedAt, isNotNull);
  });

  testWidgets('tapTurnOn_whenTheUserAllows_hidesTheReminder', (tester) async {
    repository = FakeNotificationReminderRepository();
    await pumpBanner(tester);

    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();

    expect(repository.requestCalls, 1);
    expect(banner, findsNothing);
  });

  testWidgets('tapTurnOn_whenTheUserRefuses_keepsTheReminder', (tester) async {
    repository = FakeNotificationReminderRepository(
      permissionAfterRequest: NotificationPermission.permanentlyDenied,
    );
    await pumpBanner(tester);

    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();

    expect(banner, findsOneWidget);
  });

  testWidgets(
    'tapTurnOn_whenPermanentlyDenied_opensTheSettingsAndHidesOnceAllowed',
    (tester) async {
      repository = FakeNotificationReminderRepository(
        currentPermission: NotificationPermission.permanentlyDenied,
      );
      await pumpBanner(tester);

      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expect(repository.openSettingsCalls, 1);
      expect(repository.requestCalls, 0);
      expect(banner, findsOneWidget);

      repository.currentPermission = NotificationPermission.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(banner, findsNothing);
    },
  );
}
