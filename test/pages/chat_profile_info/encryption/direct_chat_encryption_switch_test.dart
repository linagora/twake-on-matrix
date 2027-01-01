import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/group_info/datasources_impl/group_info_datasource_impl.dart';
import 'package:twake_chat/data/group_info/datasources_impl/group_info_datasource_impl.provider.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_profile_info/encryption/direct_chat_encryption_switch.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../../../data/group_info/direct_chat_fixture.dart';
import '../../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';

const _description =
    'Encryption protects new messages in this chat. Once enabled, it cannot be '
    'turned off. Previous unencrypted messages will not become encrypted.';

class _Screen {
  _Screen(this.tester, {DirectChatFixture? chat})
    : chat = chat ?? DirectChatFixture();

  final WidgetTester tester;
  final DirectChatFixture chat;
  final scheduled = FakeScheduledMessageSource();

  Switch get _switch => tester.widget<Switch>(find.byType(Switch));

  bool get isOn => _switch.value;

  bool get isActionable => _switch.onChanged != null;

  Finder get confirm => find.text('Enable encryption');

  Future<void> open() async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          groupInfoDatasourceProvider.overrideWithValue(
            GroupInfoDatasourceImpl(chat.client),
          ),
          scheduledMessageSourceProvider.overrideWithValue(scheduled),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: DirectChatEncryptionSwitch(roomId: DirectChatFixture.roomId),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapRow() async {
    await tester.tap(find.byType(LinagoraSettingItem), warnIfMissed: false);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> enable() async {
    await tapRow();
    await tapText('Enable encryption');
  }

  void toggleTwice() {
    _switch.onChanged!(true);
    _switch.onChanged!(true);
  }

  Future<void> syncEncryption() async {
    chat
      ..encrypt()
      ..sync();
    await tester.pumpAndSettle();
  }

  void expectUntouched() {
    expect(chat.writes, isEmpty);
    expect(isOn, isFalse);
    expect(isActionable, isTrue);
  }
}

void _states() {
  testWidgets('a clear chat shows the control off, with what it does', (
    tester,
  ) async {
    final screen = _Screen(tester);
    await screen.open();

    expect(find.text('End-to-end encryption'), findsOneWidget);
    expect(find.text(_description), findsOneWidget);
    expect(find.byIcon(Icons.key_outlined), findsOneWidget);
    expect(screen.isOn, isFalse);
    expect(screen.isActionable, isTrue);
  });

  for (final (name, openChat, isOn) in [
    ('without the permission', () => DirectChatFixture(ownLevel: 50), false),
    ('once encrypted', () => DirectChatFixture()..encrypt(), true),
  ]) {
    testWidgets('cannot be changed $name', (tester) async {
      final screen = _Screen(tester, chat: openChat());
      await screen.open();

      await screen.tapRow();

      expect(screen.isOn, isOn);
      expect(screen.isActionable, isFalse);
      expect(screen.confirm, findsNothing);
      expect(screen.chat.writes, isEmpty);
    });
  }
}

void _confirmation() {
  testWidgets('asks first, with the irreversible consequence', (tester) async {
    final screen = _Screen(tester);
    await screen.open();

    await screen.tapRow();

    expect(screen.confirm, findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.textContaining('you can’t turn it off'), findsOneWidget);
    expect(screen.chat.writes, isEmpty);
    expect(screen.isOn, isFalse);
  });

  testWidgets('each answer gets the full width of the dialog', (tester) async {
    final screen = _Screen(tester);
    await screen.open();

    await screen.tapRow();

    expect(
      tester.getTopLeft(find.text('Cancel')).dy,
      greaterThan(tester.getBottomLeft(screen.confirm).dy),
    );
  });

  testWidgets('cancelling changes nothing', (tester) async {
    final screen = _Screen(tester);
    await screen.open();

    await screen.tapRow();
    await screen.tapText('Cancel');

    screen.expectUntouched();
  });

  testWidgets('dismissing the dialog changes nothing', (tester) async {
    final screen = _Screen(tester);
    await screen.open();

    await screen.tapRow();
    await tester.tapAt(const Offset(1, 1));
    await tester.pumpAndSettle();

    expect(screen.confirm, findsNothing);
    screen.expectUntouched();
  });

  testWidgets('a double tap asks once', (tester) async {
    final screen = _Screen(tester);
    await screen.open();

    screen.toggleTwice();
    await tester.pumpAndSettle();

    expect(screen.confirm, findsOneWidget);
  });
}

void _success() {
  testWidgets('turns on only when the room says so', (tester) async {
    final screen = _Screen(tester);
    await screen.open();

    await screen.enable();

    expect(screen.chat.writes, hasLength(1));
    expect(screen.isOn, isFalse);
    expect(screen.isActionable, isFalse);

    await screen.syncEncryption();

    expect(screen.isOn, isTrue);
    expect(screen.isActionable, isFalse);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('ignores taps while the request runs', (tester) async {
    final screen = _Screen(tester);
    final hold = screen.chat.hold = Completer<void>();
    await screen.open();
    await screen.enable();

    await screen.tapRow();

    expect(screen.confirm, findsNothing);
    hold.complete();
    await tester.pumpAndSettle();
    expect(screen.chat.writes, hasLength(1));
  });

  testWidgets('the other person encrypting during the dialog is a success', (
    tester,
  ) async {
    final screen = _Screen(tester);
    await screen.open();
    await screen.tapRow();

    await screen.syncEncryption();
    await screen.tapText('Enable encryption');

    expect(screen.chat.writes, isEmpty);
    expect(screen.isOn, isTrue);
    expect(find.byType(SnackBar), findsNothing);
  });
}

void _failures() {
  testWidgets('a refusal is shown and the control goes back to the room', (
    tester,
  ) async {
    final screen = _Screen(tester);
    screen.chat.refuse(403, 'M_FORBIDDEN');
    await screen.open();

    await screen.enable();

    expect(find.text('No permission'), findsOneWidget);
    expect(screen.isOn, isFalse);
    expect(screen.isActionable, isTrue);
  });

  testWidgets('can be tried again after a failure', (tester) async {
    final screen = _Screen(tester);
    screen.chat.refuse(500, 'M_UNKNOWN');
    await screen.open();
    await screen.enable();

    screen.chat.refusal = null;
    await screen.enable();
    await screen.syncEncryption();

    expect(screen.chat.writes, hasLength(2));
    expect(screen.isOn, isTrue);
  });

  testWidgets('scheduled messages must be cancelled first', (tester) async {
    final screen = _Screen(tester);
    screen.scheduled.messages = [
      ScheduledMessage(
        id: 'a',
        roomId: DirectChatFixture.roomId,
        text: 'later',
        sendAt: DateTime.utc(2027),
        content: const {'msgtype': 'm.text', 'body': 'later'},
      ),
    ];
    await screen.open();

    await screen.enable();

    expect(
      find.text(
        'Messages are scheduled in this chat and would be sent unencrypted. '
        'Cancel them before enabling encryption.',
      ),
      findsOneWidget,
    );
    screen.expectUntouched();
  });

  testWidgets('a failure after the screen closed stays silent', (tester) async {
    final screen = _Screen(tester);
    final hold = screen.chat.hold = Completer<void>();
    screen.chat.refuse(403, 'M_FORBIDDEN');
    await screen.open();
    await screen.enable();

    await tester.pumpWidget(const SizedBox.shrink());
    hold.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}

void main() {
  setUpAll(() => getIt.registerSingleton(ResponsiveUtils()));
  tearDownAll(getIt.reset);

  _states();
  _confirmation();
  _success();
  _failures();
}
