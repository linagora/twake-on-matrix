import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/data/scheduled_message/datasources_impl/scheduled_message_source.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_input_row.dart';
import 'package:twake_chat/pages/chat/chat_input_row_mobile.dart';
import 'package:twake_chat/pages/chat/chat_input_row_send_btn.dart';
import 'package:twake_chat/pages/chat/chat_input_row_style.dart';
import 'package:twake_chat/pages/chat/chat_input_row_web.dart';
import 'package:twake_chat/pages/chat/input_bar/focus_suggestion_controller.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/widgets/scheduled_messages_button.dart';
import 'package:twake_chat/pages/chat/send_menu_action.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';

import '../../domain/scheduled_message/usecases/fake_scheduled_message_source.dart';
import '../../fake_client.dart';
import '../../utils/app_theme.dart';

// Which message field a chat gets (review of #3843): the compact composer is
// for a wide screen; a phone keeps its own row, whatever the device stored.

const _roomId = '!room:example.org';
const _phone = Size(390, 844);
const _wide = Size(1200, 900);

class _Client extends Client {
  _Client()
    : super(
        'chat-input-row-composer-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => '@me:example.org';
}

/// An open chat with nothing typed, no reply, no edit, no recording.
class _Chat extends Fake implements ChatController {
  _Chat(this.room);

  @override
  final Room room;

  @override
  Timeline? get timeline => null;

  @override
  bool get selectMode => false;

  @override
  bool isThread = false;

  @override
  void openScheduledMessages() {}

  @override
  final responsive = getIt.get<ResponsiveUtils>();

  @override
  final audioRecordStateNotifier = ValueNotifier(AudioRecordState.initial);

  @override
  final recordDurationWebNotifier = ValueNotifier(0);

  @override
  final holdRecordingNotifier = ValueNotifier(false);

  @override
  final sendController = TextEditingController();

  @override
  final inputText = ValueNotifier('');

  @override
  final editEventNotifier = ValueNotifier<Event?>(null);

  @override
  final replyEventNotifier = ValueNotifier<Event?>(null);

  @override
  final showEmojiPickerNotifier = ValueNotifier(false);

  @override
  final chatComposerTypeAheadKey = const ValueKey<String>('composer');

  @override
  final rawKeyboardListenerFocusNode = FocusNode();

  @override
  FocusNode inputFocus = FocusNode();

  @override
  SuggestionsController<Map<String, String?>> suggestionsController =
      SuggestionsController();

  @override
  final focusSuggestionController = FocusSuggestionController();

  @override
  AutoScrollController suggestionScrollController = AutoScrollController();

  @override
  void replaceDraft(String text) {}

  @override
  void onInputBarChanged(String text) {}

  @override
  void onInputBarSubmitted() {}

  @override
  final schedulingNotifier = ValueNotifier(false);

  @override
  List<SendMenuAction> sendMenuActions() => const [];

  @override
  void onSendMenuAction(SendMenuAction action) {}

  @override
  void onPasteImages(List<MatrixFile> images) {}

  @override
  void onEmojiAction(TapDownDetails tapDownDetails) {}

  @override
  void cancelEditEventAction() {}

  @override
  void onSendFileClick(BuildContext context) {}

  @override
  Future<void> onTapRecorderWeb({required BuildContext context}) async {}

  @override
  Future<void> discardRecordWeb() async {}

  @override
  Future<void> sendVoiceMessageWeb() async {}

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) => '_Chat';
}

/// The message field of a chat on a screen of [size], the composer style
/// stored as [composerStyle].
Future<void> _pumpField(
  WidgetTester tester, {
  required Size size,
  required String composerStyle,
  _Chat? chat,
  ThemeData? theme,
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues({
    SettingKeys.composerStyle: composerStyle,
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  chat ??= _Chat(Room(id: '!room:example.org', client: _Client()));
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: overrides,
      child: MaterialApp(
        theme:
            theme ??
            ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ChatInputRow(chat),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Finder get _sendButton => find.byType(ChatInputRowSendBtn);

void main() {
  setUp(() {
    getIt
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton(const SearchEngine());
  });
  tearDown(() async => getIt.reset());

  group('a wide screen with the compact composer', () {
    testWidgets('has one send button, inside the composer', (tester) async {
      await _pumpField(tester, size: _wide, composerStyle: 'compact');

      expect(_sendButton, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ChatInputRowWeb),
          matching: _sendButton,
        ),
        findsOneWidget,
      );
    });
  });

  group('a wide screen with the classic bar', () {
    testWidgets('keeps the send button outside the field, at its right', (
      tester,
    ) async {
      await _pumpField(tester, size: _wide, composerStyle: 'classic');

      expect(_sendButton, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ChatInputRowWeb),
          matching: _sendButton,
        ),
        findsNothing,
      );
    });
  });

  group('a phone that stored the compact composer', () {
    testWidgets('still gets the row of a phone', (tester) async {
      await _pumpField(tester, size: _phone, composerStyle: 'compact');

      expect(find.byType(ChatInputRowMobile), findsOneWidget);
      expect(find.byType(ChatInputRowWeb), findsNothing);
    });

    testWidgets('keeps one send button, outside the field', (tester) async {
      await _pumpField(tester, size: _phone, composerStyle: 'compact');

      expect(_sendButton, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ChatInputRowMobile),
          matching: _sendButton,
        ),
        findsNothing,
      );
    });
  });

  group('the field of the dark theme leaves the frame visible', () {
    for (final (name, size, composerStyle) in [
      ('on a phone', _phone, 'classic'),
      ('in the classic bar', _wide, 'classic'),
      ('in the compact composer', _wide, 'compact'),
    ]) {
      testWidgets(name, (tester) async {
        final theme = await appThemeOf(tester, Brightness.dark);

        await _pumpField(
          tester,
          size: size,
          composerStyle: composerStyle,
          theme: theme,
        );

        final field = tester.widget<InputDecorator>(
          find.byType(InputDecorator),
        );
        expect(field.decoration.filled, isFalse);
      });
    }
  });

  _scheduledMessagesButtonTests();
}

void _scheduledMessagesButtonTests() =>
    group('the scheduled messages button', () {
      final button = find.byTooltip('Scheduled messages');
      late _Chat chat;
      late FakeScheduledMessageSource source;

      setUp(() {
        PlatformInfos.isTestingForIOS = true;
        addTearDown(() => PlatformInfos.isTestingForIOS = false);
        chat = _Chat(Room(id: _roomId, client: _Client()));
        source = FakeScheduledMessageSource()
          ..messages = [
            ScheduledMessage(
              id: 'a',
              roomId: _roomId,
              text: 'later',
              sendAt: DateTime(2026, 6, 16, 10),
              content: const {},
            ),
          ];
      });

      Future<void> pumpRow(
        WidgetTester tester, {
        Size size = _phone,
        String composerStyle = 'classic',
        Client? activeClient,
      }) => _pumpField(
        tester,
        size: size,
        composerStyle: composerStyle,
        chat: chat,
        overrides: [
          activeMatrixClientProvider.overrideWith(
            (_) => activeClient ?? chat.room.client,
          ),
          scheduledMessageSourceProvider.overrideWithValue(source),
        ],
      );

      double rightPadding(WidgetTester tester) =>
          (tester
                      .widget<Padding>(
                        find
                            .descendant(
                              of: find.byType(ScheduledMessagesButton),
                              matching: find.byType(Padding),
                            )
                            .first,
                      )
                      .padding
                  as EdgeInsets)
              .right;

      testWidgets('is hidden in a thread', (tester) async {
        chat.isThread = true;

        await pumpRow(tester);

        expect(button, findsNothing);
      });

      testWidgets('is hidden outside Android and iOS', (tester) async {
        PlatformInfos.isTestingForIOS = false;

        await pumpRow(tester);

        expect(button, findsNothing);
      });

      testWidgets('is hidden when the room is of another account', (
        tester,
      ) async {
        await pumpRow(tester, activeClient: _Client());

        expect(button, findsNothing);
      });

      testWidgets('stops leaving room for the microphone during a reply', (
        tester,
      ) async {
        await pumpRow(tester);
        expect(rightPadding(tester), ChatInputRowStyle.recorderWidth);

        chat.replyEventNotifier.value = Event(
          content: const {'body': 'Hello', 'msgtype': MessageTypes.Text},
          type: EventTypes.Message,
          eventId: r'$first',
          senderId: '@bob:example.org',
          originServerTs: DateTime(2026, 6, 15),
          room: chat.room,
        );
        await tester.pump();

        expect(rightPadding(tester), 0);
      });

      testWidgets('sits in the classic bar of a wide screen', (tester) async {
        await pumpRow(tester, size: _wide);

        expect(
          find.descendant(of: find.byType(ChatInputRowWeb), matching: button),
          findsOneWidget,
        );
      });

      testWidgets('sits before Send in the compact composer of a wide screen', (
        tester,
      ) async {
        await pumpRow(tester, size: _wide, composerStyle: 'compact');

        expect(
          find.descendant(of: find.byType(ChatInputRowWeb), matching: button),
          findsOneWidget,
        );
        expect(
          tester.getCenter(button).dx,
          lessThan(tester.getCenter(_sendButton).dx),
        );
      });
    });
