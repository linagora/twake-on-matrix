import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:social_media_recorder/screen/social_media_recorder.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/domain/account/entities/account_boot_snapshot.dart';
import 'package:twake_chat/providers/account_boot_snapshot_provider.dart';
import 'package:twake_chat/providers/boot_clients_provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_input_row.dart';
import 'package:twake_chat/pages/chat/input_bar/focus_suggestion_controller.dart';
import 'package:twake_chat/pages/chat/send_menu_action.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';

import '../../fake_client.dart';

const _record = 'Record voice message';
const _sendRecording = 'Send voice message';
const _cancelRecording = 'Cancel recording';

class _Client extends Client {
  _Client()
    : super(
        'chat-input-row-voice-test',
        httpClient: FakeMatrixApi(),
        database: MockDatabase(),
      );

  @override
  String? get userID => '@me:example.org';
}

class _Chat extends Fake implements ChatController {
  _Chat(this.room);

  @override
  final Room room;

  final calls = <String>[];

  @override
  Timeline? get timeline => null;

  @override
  bool get selectMode => false;

  @override
  bool get isThread => false;

  @override
  final responsive = getIt.get<ResponsiveUtils>();

  @override
  final audioRecordStateNotifier = ValueNotifier(AudioRecordState.initial);

  @override
  final recordDurationWebNotifier = ValueNotifier(0);

  @override
  final sendController = TextEditingController();

  @override
  final inputText = ValueNotifier('');

  @override
  final editEventNotifier = ValueNotifier<Event?>(null);

  @override
  final replyEventNotifier = ValueNotifier<Event?>(null);

  @override
  final schedulingNotifier = ValueNotifier(false);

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
  Future<void> onTapRecorderWeb({required BuildContext context}) async {
    calls.add('start');
    audioRecordStateNotifier.value = AudioRecordState.recording;
  }

  @override
  Future<void> discardRecordWeb() async {
    calls.add('discard');
    audioRecordStateNotifier.value = AudioRecordState.initial;
  }

  @override
  Future<void> sendVoiceMessageWeb() async {
    calls.add('send');
    audioRecordStateNotifier.value = AudioRecordState.initial;
  }

  @override
  void startRecording() =>
      audioRecordStateNotifier.value = AudioRecordState.recording;

  @override
  void stopRecording() =>
      audioRecordStateNotifier.value = AudioRecordState.initial;

  @override
  void onLongPressAudioRecordInMobile() {}

  @override
  void replaceDraft(String text) {}

  @override
  void onInputBarChanged(String text) {}

  @override
  void onInputBarSubmitted() {}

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
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) => '_Chat';
}

Future<_Chat> _pumpPhone(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final chat = _Chat(Room(id: '!room:example.org', client: _Client()));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        bootAccountSnapshotProvider.overrideWithValue(
          const AccountBootSnapshot(),
        ),
        bootClientsProvider.overrideWithValue(const []),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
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
  return chat;
}

void main() {
  setUp(() {
    PlatformInfos.isTestingForAndroid = true;
    getIt
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton(const SearchEngine());
  });
  tearDown(() async {
    PlatformInfos.isTestingForAndroid = false;
    await getIt.reset();
  });

  group('with nothing typed', () {
    testWidgets('a focusable Record voice message button starts a recording '
        'with one tap', (tester) async {
      final handle = tester.ensureSemantics();
      final chat = await _pumpPhone(tester);

      expect(
        tester.getSemantics(find.bySemanticsLabel(_record)),
        containsSemantics(
          label: _record,
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      tester.semantics.tap(find.semantics.byLabel(_record));
      await tester.pump();

      expect(chat.calls, ['start']);
      handle.dispose();
    });

    testWidgets('the record button has a name and a tap target', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpPhone(tester);

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  group('while recording', () {
    testWidgets('the elapsed time is in the recording label', (tester) async {
      final handle = tester.ensureSemantics();
      final chat = await _pumpPhone(tester);
      chat.audioRecordStateNotifier.value = AudioRecordState.recording;
      chat.recordDurationWebNotifier.value = 75;
      await tester.pump();

      expect(find.bySemanticsLabel('Recording 01:15'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Send voice message stops and sends the recording', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final chat = await _pumpPhone(tester);
      chat.audioRecordStateNotifier.value = AudioRecordState.recording;
      await tester.pump();

      expect(
        tester.getSemantics(find.bySemanticsLabel(_sendRecording)),
        containsSemantics(
          label: _sendRecording,
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      tester.semantics.tap(find.semantics.byLabel(_sendRecording));
      await tester.pump();

      expect(chat.calls, ['send']);
      expect(find.bySemanticsLabel(_record), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Cancel recording discards it without sending', (tester) async {
      final handle = tester.ensureSemantics();
      final chat = await _pumpPhone(tester);
      chat.audioRecordStateNotifier.value = AudioRecordState.recording;
      await tester.pump();

      expect(
        tester.getSemantics(find.bySemanticsLabel(_cancelRecording)),
        containsSemantics(
          label: _cancelRecording,
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      tester.semantics.tap(find.semantics.byLabel(_cancelRecording));
      await tester.pump();

      expect(chat.calls, ['discard']);
      expect(find.bySemanticsLabel(_record), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Stop and Cancel have a name and a tap target', (tester) async {
      final handle = tester.ensureSemantics();
      final chat = await _pumpPhone(tester);
      chat.audioRecordStateNotifier.value = AudioRecordState.recording;
      await tester.pump();

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  testWidgets('a hold recording shows neither Cancel nor Send of the tap '
      'path', (tester) async {
    final handle = tester.ensureSemantics();
    await _pumpPhone(tester);

    tester
        .widget<SocialMediaRecorder>(find.byType(SocialMediaRecorder))
        .startRecording!();
    await tester.pump();

    expect(find.bySemanticsLabel(_cancelRecording), findsNothing);
    expect(find.bySemanticsLabel(_sendRecording), findsNothing);
    handle.dispose();
  });

  group('with a draft', () {
    testWidgets('the record button gives way to Send', (tester) async {
      final handle = tester.ensureSemantics();
      final chat = await _pumpPhone(tester);
      chat.inputText.value = 'hello';
      await tester.pump();

      expect(find.bySemanticsLabel(_record), findsNothing);
      expect(find.byTooltip('Send'), findsOneWidget);
      handle.dispose();
    });
  });
}
