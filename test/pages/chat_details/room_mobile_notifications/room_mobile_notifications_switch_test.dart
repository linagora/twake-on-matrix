import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/room_notifications/repositories/mobile_notifications_repository_impl.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/room_notifications/exceptions/mobile_notifications_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/room_mobile_notifications/room_mobile_notifications_switch.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import 'fake_mobile_notifications_repository.dart';

const _roomId = '!team:example.org';

Future<void> _pump(
  WidgetTester tester,
  FakeMobileNotificationsRepository repository,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mobileNotificationsRepositoryProvider.overrideWithValue(repository),
      ],
      child: const MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(body: RoomMobileNotificationsSwitch(roomId: _roomId)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

bool _isOn(WidgetTester tester) =>
    tester.widget<Switch>(find.byType(Switch)).value;

Future<void> _toggle(WidgetTester tester) async {
  await tester.tap(find.byType(LinagoraSettingItem));
  await tester.pump();
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  testWidgets('is off when the phone gets no push for the room', (
    tester,
  ) async {
    await _pump(tester, FakeMobileNotificationsRepository(isEnabled: false));

    expect(find.text('Mobile notifications'), findsOneWidget);
    expect(_isOn(tester), isFalse);
  });

  testWidgets('saves the other value on tap', (tester) async {
    final repository = FakeMobileNotificationsRepository();
    await _pump(tester, repository);

    await _toggle(tester);
    await tester.pumpAndSettle();

    expect(repository.saves, [(roomId: _roomId, isEnabled: false)]);
    expect(_isOn(tester), isFalse);
  });

  testWidgets('ignores taps until the current value is known', (tester) async {
    final repository = FakeMobileNotificationsRepository(isLoading: true);
    await _pump(tester, repository);

    await _toggle(tester);

    expect(repository.saves, isEmpty);
  });

  testWidgets('a save that fails after the screen closed stays silent', (
    tester,
  ) async {
    final repository = FakeMobileNotificationsRepository()
      ..hold = Completer<void>()
      ..failure = const MobileNotificationsSaveFailedException(cause: 'x');
    await _pump(tester, repository);
    await _toggle(tester);

    await tester.pumpWidget(const SizedBox.shrink());
    repository.hold!.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('ignores taps while a save is running', (tester) async {
    final repository = FakeMobileNotificationsRepository()
      ..hold = Completer<void>();
    await _pump(tester, repository);

    await _toggle(tester);
    await _toggle(tester);

    expect(repository.saves, hasLength(1));
    repository.hold!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('says that the save failed and can be tried again', (
    tester,
  ) async {
    final repository = FakeMobileNotificationsRepository()
      ..failure = const MobileNotificationsSaveFailedException(cause: 'x');
    await _pump(tester, repository);

    await _toggle(tester);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Oops, something went wrong…'), findsOneWidget);
    expect(_isOn(tester), isTrue);
    await _toggle(tester);
    expect(repository.saves, hasLength(2));
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
