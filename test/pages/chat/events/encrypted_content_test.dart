import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/encryption.dart' hide EncryptedContent;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/domain/encryption/entities/undecryptable_reason.dart';
import 'package:twake_chat/pages/chat/events/encrypted_content.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/undecryptable_help_extension.dart';

class _FakeClient extends Fake implements Client {
  _FakeClient({required this.isUnknownSession});

  @override
  final bool isUnknownSession;
}

class _HelpCase {
  const _HelpCase({
    required this.description,
    required this.helpText,
    this.membershipAtEvent = 'join',
    this.body = DecryptException.unknownSession,
    this.isDeviceVerified = true,
    this.isShown = true,
  });

  final String description;
  final String helpText;
  final String membershipAtEvent;
  final String body;
  final bool isDeviceVerified;
  final bool isShown;
}

class _EncryptedContentHarness {
  static const _beforeJoinedHelp =
      'This message was sent before you joined this chat, '
      'so no key exists for it.';
  static const _noKeyHelp =
      'No key for this message has reached this device. '
      'It was probably sent before this device could receive it.';
  static const _verifyDeviceHelp =
      'Verify this device with your recovery key to read it.';

  static const cases = [
    _HelpCase(
      description:
          'GIVEN a message sent before the user joined\n'
          'THEN the before-joined help is shown\n',
      membershipAtEvent: 'leave',
      helpText: _beforeJoinedHelp,
    ),
    _HelpCase(
      description:
          'GIVEN a message whose key never reached a verified device\n'
          'THEN the no-key help is shown\n',
      helpText: _noKeyHelp,
    ),
    _HelpCase(
      description:
          'GIVEN a message whose key is missing on an unverified device\n'
          'THEN the verify-device help is shown\n',
      isDeviceVerified: false,
      helpText: _verifyDeviceHelp,
    ),
    corruptedChannel,
  ];

  static const corruptedChannel = _HelpCase(
    description:
        'GIVEN a message from a corrupted channel on an unverified device\n'
        'THEN the verify-device help is not shown\n',
    body: DecryptException.channelCorrupted,
    isDeviceVerified: false,
    helpText: _verifyDeviceHelp,
    isShown: false,
  );

  static UndecryptableReason reasonOf(_HelpCase helpCase) =>
      _undecryptable(helpCase).undecryptableReason;

  static Event _undecryptable(_HelpCase helpCase) => Event(
    content: {
      'msgtype': MessageTypes.BadEncrypted,
      'body': helpCase.body,
      'can_request_session': true,
    },
    type: EventTypes.Encrypted,
    eventId: '\$encrypted',
    senderId: '@alice:example.abc',
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1700000000000),
    unsigned: {'membership': helpCase.membershipAtEvent},
    room: Room(
      id: '!room:example.abc',
      client: _FakeClient(isUnknownSession: !helpCase.isDeviceVerified),
    ),
  );

  static Future<void> expectHelp(
    WidgetTester tester,
    _HelpCase helpCase,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        home: Scaffold(body: EncryptedContent(event: _undecryptable(helpCase))),
      ),
    );

    expect(
      find.text(helpCase.helpText),
      helpCase.isShown ? findsOneWidget : findsNothing,
    );
  }
}

void main() {
  for (final helpCase in _EncryptedContentHarness.cases) {
    testWidgets(
      helpCase.description,
      (tester) => _EncryptedContentHarness.expectHelp(tester, helpCase),
    );
  }

  test('GIVEN a message from a corrupted channel\n'
      'THEN its reason is channelCorrupted\n', () {
    expect(
      _EncryptedContentHarness.reasonOf(
        _EncryptedContentHarness.corruptedChannel,
      ),
      UndecryptableReason.channelCorrupted,
    );
  });
}
