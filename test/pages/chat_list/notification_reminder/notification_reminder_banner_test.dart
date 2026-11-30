import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/notifications/repositories/notification_reminder_repository_impl.provider.dart';
import 'package:twake_chat/domain/notifications/entities/notification_permission.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_list/notification_reminder/notification_reminder_banner.dart';

import '../../../domain/notifications/fake_notification_reminder_repository.dart';

final _banner = find.text('Notifications are turned off');

Future<void> _pumpBanner(
  WidgetTester tester,
  FakeNotificationReminderRepository repository,
) async {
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

Future<void> _tapAndSettle(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> _showsTheReminderWhenDenied(WidgetTester tester) async {
  await _pumpBanner(tester, FakeNotificationReminderRepository());

  expect(_banner, findsOneWidget);
  expect(find.text('Turn on'), findsOneWidget);
  expect(find.text('Not now'), findsOneWidget);
}

Future<void> _showsNothingWhenGranted(WidgetTester tester) async {
  await _pumpBanner(
    tester,
    FakeNotificationReminderRepository(
      currentPermission: NotificationPermission.granted,
    ),
  );

  expect(_banner, findsNothing);
}

Future<void> _showsNothingWhenDismissedRecently(WidgetTester tester) async {
  await _pumpBanner(
    tester,
    FakeNotificationReminderRepository(
      storedDismissedAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
  );

  expect(_banner, findsNothing);
}

Future<void> _notNowHidesTheReminderAndKeepsTheDate(WidgetTester tester) async {
  final repository = FakeNotificationReminderRepository();
  await _pumpBanner(tester, repository);

  await _tapAndSettle(tester, 'Not now');

  expect(_banner, findsNothing);
  expect(repository.storedDismissedAt, isNotNull);
}

Future<void> _turnOnHidesTheReminderOnceAllowed(WidgetTester tester) async {
  final repository = FakeNotificationReminderRepository();
  await _pumpBanner(tester, repository);

  await _tapAndSettle(tester, 'Turn on');

  expect(repository.requestCalls, 1);
  expect(_banner, findsNothing);
}

Future<void> _turnOnKeepsTheReminderWhenRefused(WidgetTester tester) async {
  await _pumpBanner(
    tester,
    FakeNotificationReminderRepository(
      permissionAfterRequest: NotificationPermission.permanentlyDenied,
    ),
  );

  await _tapAndSettle(tester, 'Turn on');

  expect(_banner, findsOneWidget);
}

Future<void> _turnOnOpensTheSettingsAndHidesOnceAllowed(
  WidgetTester tester,
) async {
  final repository = FakeNotificationReminderRepository(
    currentPermission: NotificationPermission.permanentlyDenied,
  );
  await _pumpBanner(tester, repository);

  await _tapAndSettle(tester, 'Turn on');
  expect(repository.openSettingsCalls, 1);
  expect(repository.requestCalls, 0);
  expect(_banner, findsOneWidget);

  repository.currentPermission = NotificationPermission.granted;
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();

  expect(_banner, findsNothing);
}

Future<void> _actionsFitWithLargeTextOnANarrowPhone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(320, 800);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await _pumpBanner(tester, FakeNotificationReminderRepository());

  expect(tester.takeException(), isNull);
  expect(find.text('Turn on').hitTestable(), findsOneWidget);
  expect(find.text('Not now').hitTestable(), findsOneWidget);
}

void main() {
  testWidgets(
    'build_whenNotificationsAreDenied_showsTheReminder',
    _showsTheReminderWhenDenied,
  );
  testWidgets(
    'build_whenNotificationsAreGranted_showsNothing',
    _showsNothingWhenGranted,
  );
  testWidgets(
    'build_whenDismissedRecently_showsNothing',
    _showsNothingWhenDismissedRecently,
  );
  testWidgets(
    'tapNotNow_always_hidesTheReminderAndKeepsTheDate',
    _notNowHidesTheReminderAndKeepsTheDate,
  );
  testWidgets(
    'tapTurnOn_whenTheUserAllows_hidesTheReminder',
    _turnOnHidesTheReminderOnceAllowed,
  );
  testWidgets(
    'tapTurnOn_whenTheUserRefuses_keepsTheReminder',
    _turnOnKeepsTheReminderWhenRefused,
  );
  testWidgets(
    'tapTurnOn_whenPermanentlyDenied_opensTheSettingsAndHidesOnceAllowed',
    _turnOnOpensTheSettingsAndHidesOnceAllowed,
  );
  testWidgets(
    'build_withLargeTextOnANarrowPhone_keepsBothActionsVisible',
    _actionsFitWithLargeTextOnANarrowPhone,
  );
}
