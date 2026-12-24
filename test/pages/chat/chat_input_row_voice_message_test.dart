import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:matrix/matrix.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:record/record.dart';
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
import '../../fake_record_platform.dart';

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
  void startRecording() {
    holdRecordingNotifier.value = true;
    audioRecordStateNotifier.value = AudioRecordState.recording;
  }

  @override
  void stopRecording() {
    holdRecordingNotifier.value = false;
    audioRecordStateNotifier.value = AudioRecordState.initial;
  }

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

void _nothingTypedTests() {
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

  testWidgets('the record button has a name and a tap target', (tester) async {
    final handle = tester.ensureSemantics();
    await _pumpPhone(tester);

    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}

void _recordingTests() {
  testWidgets('the elapsed time is in the recording label', (tester) async {
    final handle = tester.ensureSemantics();
    final chat = await _pumpPhone(tester);
    chat.audioRecordStateNotifier.value = AudioRecordState.recording;
    chat.recordDurationWebNotifier.value = 75;
    await tester.pump();

    expect(find.bySemanticsLabel('Recording 01:15'), findsOneWidget);
    handle.dispose();
  });

  const buttons = {
    'Send voice message stops and sends the recording': (
      _sendRecording,
      'send',
    ),
    'Cancel recording discards it without sending': (
      _cancelRecording,
      'discard',
    ),
  };
  for (final MapEntry(key: name, value: (label, call)) in buttons.entries) {
    testWidgets(name, (tester) async {
      final handle = tester.ensureSemantics();
      final chat = await _pumpPhone(tester);
      chat.audioRecordStateNotifier.value = AudioRecordState.recording;
      await tester.pump();

      expect(
        tester.getSemantics(find.bySemanticsLabel(label)),
        containsSemantics(
          label: label,
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      tester.semantics.tap(find.semantics.byLabel(label));
      await tester.pump();

      expect(chat.calls, [call]);
      expect(find.bySemanticsLabel(_record), findsOneWidget);
      handle.dispose();
    });
  }

  testWidgets('Stop and Cancel have a name and a tap target', (tester) async {
    final handle = tester.ensureSemantics();
    final chat = await _pumpPhone(tester);
    chat.audioRecordStateNotifier.value = AudioRecordState.recording;
    await tester.pump();

    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}

void _holdAndDraftTests() {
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

  testWidgets('with a draft, the record button gives way to Send', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final chat = await _pumpPhone(tester);
    chat.inputText.value = 'hello';
    await tester.pump();

    expect(find.bySemanticsLabel(_record), findsNothing);
    expect(find.byTooltip('Send'), findsOneWidget);
    handle.dispose();
  });
}

Iterable<FocusNode> _micNodes() =>
    FocusManager.instance.rootScope.traversalDescendants.where((node) {
      final context = node.context;
      return context != null &&
          node is! FocusScopeNode &&
          find
              .descendant(
                of: find.byElementPredicate(
                  (element) => element == context,
                  skipOffstage: false,
                ),
                matching: find.byType(SocialMediaRecorder, skipOffstage: false),
                skipOffstage: false,
              )
              .evaluate()
              .isNotEmpty;
    });

Future<void> _focusMic(WidgetTester tester) async {
  _micNodes().single.requestFocus();
  await tester.pump();
}

Event _message(Room room) => Event(
  content: {'msgtype': MessageTypes.Text, 'body': 'question'},
  type: EventTypes.Message,
  eventId: r'$question',
  senderId: '@bob:example.org',
  originServerTs: DateTime(2026, 12, 23),
  room: room,
);

final _activationKeys = {
  'Enter': LogicalKeyboardKey.enter,
  'Space': LogicalKeyboardKey.space,
};

final _hidingTheMic = <String, void Function(_Chat)>{
  'some text': (chat) => chat.inputText.value = 'hello',
  'a reply': (chat) => chat.replyEventNotifier.value = _message(chat.room),
};

void _keyboardTests() {
  for (final MapEntry(key: name, value: key) in _activationKeys.entries) {
    testWidgets('the visible microphone takes focus and $name records', (
      tester,
    ) async {
      final chat = await _pumpPhone(tester);

      await _focusMic(tester);
      await tester.sendKeyEvent(key);
      await tester.pump();

      expect(chat.calls, ['start']);
    });
  }

  for (final MapEntry(key: cause, value: hide) in _hidingTheMic.entries) {
    testWidgets('the microphone hidden by $cause cannot take keyboard focus', (
      tester,
    ) async {
      final chat = await _pumpPhone(tester);
      hide(chat);
      await tester.pump(const Duration(milliseconds: 500));

      expect(_micNodes(), isEmpty);
    });

    testWidgets('a focused microphone hidden by $cause ignores Enter and '
        'Space', (tester) async {
      final chat = await _pumpPhone(tester);
      await _focusMic(tester);

      hide(chat);
      await tester.pump(const Duration(milliseconds: 500));
      for (final key in _activationKeys.values) {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }

      expect(chat.calls, isEmpty);
    });
  }
}

void _grantMicrophone(WidgetTester tester) {
  final temp = Directory.systemTemp.createTempSync('hold_recording_test_');
  final recorder = RecordPlatform.instance;
  final paths = PathProviderPlatform.instance;
  RecordPlatform.instance = FakeRecordPlatform();
  PathProviderPlatform.instance = FakePathProvider(temp);
  final channels = <String, Object>{
    'flutter.baseflow.com/permissions/methods': 1,
    'vibration': false,
  };
  final messenger = tester.binding.defaultBinaryMessenger;
  for (final MapEntry(key: name, value: answer) in channels.entries) {
    messenger.setMockMethodCallHandler(
      MethodChannel(name),
      (_) async => answer,
    );
  }
  addTearDown(() {
    for (final name in channels.keys) {
      messenger.setMockMethodCallHandler(MethodChannel(name), null);
    }
    RecordPlatform.instance = recorder;
    PathProviderPlatform.instance = paths;
    temp.deleteSync(recursive: true);
  });
}

Future<void> _lockHoldRecording(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byType(SocialMediaRecorder)),
  );
  await tester.pump(const Duration(milliseconds: 200));
  for (var i = 0; i < 4; i++) {
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await gesture.up();
  await tester.pump(const Duration(seconds: 1));
}

void _lockedHoldTests() {
  testWidgets('a locked hold recording gives a screen reader its own Cancel', (
    tester,
  ) async {
    _grantMicrophone(tester);
    final handle = tester.ensureSemantics();
    final chat = await _pumpPhone(tester);
    await _lockHoldRecording(tester);
    expect(chat.holdRecordingNotifier.value, isTrue);
    expect(find.text('Cancel'), findsOneWidget);

    final cancel = find.semantics.byLabel('Cancel');
    final record = find.semantics.byLabel(_record).evaluate().length;
    final reachable = cancel.evaluate().isNotEmpty;
    if (reachable) {
      tester.semantics.tap(cancel);
      await tester.pump(const Duration(seconds: 1));
    }
    final stillRecording = chat.holdRecordingNotifier.value;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    handle.dispose();

    expect(reachable, isTrue, reason: 'Cancel is in the semantics tree');
    expect(record, 0);
    expect(stillRecording, isFalse);
  });

  testWidgets('the idle microphone is one button, read once', (tester) async {
    final handle = tester.ensureSemantics();
    await _pumpPhone(tester);

    expect(find.semantics.byLabel(RegExp(_record)), findsOne);
    final mic = tester.getSemantics(find.bySemanticsLabel(_record));
    expect(mic.label, _record);
    expect(mic.childrenCount, 0);
    handle.dispose();
  });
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

  group('with nothing typed', _nothingTypedTests);
  group('while recording', _recordingTests);
  _holdAndDraftTests();
  group('with a keyboard', _keyboardTests);
  group('the hold recorder', _lockedHoldTests);
}
