import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:record/record.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_input_row_send_btn.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';

import '../../fake_record_platform.dart';

class _Composer with AudioMixin {}

typedef _Gate = void Function(FakeRecordPlatform, Completer<void>);

late Directory _temp;
late FakeRecordPlatform _recorder;
late FakePathProvider _paths;
late _Composer _composer;
late BuildContext _context;

Finder _iconButton(String imagePath) => find.byWidgetPredicate(
  (widget) => widget is TwakeIconButton && widget.imagePath == imagePath,
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
}

Future<void> _pumpChat(WidgetTester tester) => tester.pumpWidget(
  MaterialApp(
    localizationsDelegates: L10n.localizationsDelegates,
    supportedLocales: L10n.supportedLocales,
    home: Scaffold(
      body: Builder(
        builder: (context) {
          _context = context;
          return ChatInputRowSendBtn(
            inputText: ValueNotifier(''),
            onTap: () {},
            audioRecordStateNotifier: _composer.audioRecordStateNotifier,
            onFinishRecorderWeb: () {},
            onDeleteRecorderWeb: () {},
          );
        },
      ),
    ),
  ),
);

Future<void> _closeChat(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  _composer.disposeAudioMixin();
  await _settle(tester);
}

Future<void> _record(WidgetTester tester) async {
  await _pumpChat(tester);
  unawaited(_composer.onTapRecorderWeb(context: _context));
  await _settle(tester);
}

Future<void> _closeWhileWaiting(WidgetTester tester, _Gate gate) async {
  final answer = Completer<void>();
  gate(_recorder, answer);
  await _pumpChat(tester);
  Object? error;
  unawaited(
    _composer
        .onTapRecorderWeb(context: _context)
        .catchError((Object e) => error = e),
  );
  await _settle(tester);

  await _closeChat(tester);
  answer.complete();
  await _settle(tester);

  expect(error, isNull);
  expect(tester.takeException(), isNull);
  expect(_recorder.recording, isFalse);
  expect(_temp.listSync(), isEmpty);
}

void _startingTests() {
  testWidgets('two quick activations start one recording', (tester) async {
    _recorder.permissionGate = Completer<void>();
    await _pumpChat(tester);

    unawaited(_composer.onTapRecorderWeb(context: _context));
    unawaited(_composer.onTapRecorderWeb(context: _context));
    _recorder.permissionGate!.complete();
    await _settle(tester);

    expect(_recorder.starts, 1);
    await _closeChat(tester);
  });

  final waits = <String, (_Gate, int)>{
    'the permission answer': ((r, c) => r.permissionGate = c, 0),
    'the encoder check': ((r, c) => r.encoderGate = c, 0),
    'the recorder to start': ((r, c) => r.startGate = c, 1),
  };
  for (final MapEntry(key: wait, value: (gate, starts)) in waits.entries) {
    testWidgets('closing the chat while waiting for $wait neither throws nor '
        'leaves a recording or its file', (tester) async {
      await _closeWhileWaiting(tester, gate);

      expect(_recorder.starts, starts);
    });
  }
}

void _holdOverlapTests() {
  final waits = <String, _Gate>{
    'the permission answer': (r, c) => r.permissionGate = c,
    'the encoder check': (r, c) => r.encoderGate = c,
    'the temporary directory': (r, c) => _paths.gate = c,
  };
  for (final MapEntry(key: wait, value: gate) in waits.entries) {
    testWidgets('a hold recording made while the tap waits for $wait leaves '
        'the tap not recording', (tester) async {
      final answer = Completer<void>();
      gate(_recorder, answer);
      await _pumpChat(tester);
      unawaited(_composer.onTapRecorderWeb(context: _context));
      await _settle(tester);

      _composer.startRecording();
      _composer.stopRecording();
      answer.complete();
      await _settle(tester);

      final starts = _recorder.starts;
      final state = _composer.audioRecordStateNotifier.value;
      await _closeChat(tester);
      expect(starts, 0);
      expect(state, AudioRecordState.initial);
    });
  }
}

Future<void> _waitForSamples(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void _waveformTests() {
  testWidgets('the waveform of a recording holds nothing of a cancelled one', (
    tester,
  ) async {
    _recorder.amplitude = -10;
    await _record(tester);
    await _waitForSamples(tester);
    unawaited(_composer.discardRecordWeb());
    await _settle(tester);

    _recorder.amplitude = -40;
    unawaited(_composer.onTapRecorderWeb(context: _context));
    await _settle(tester);
    await _waitForSamples(tester);
    unawaited(_composer.stopRecordWeb());
    await _settle(tester);

    final waveform = _composer.convertWaveformWeb();
    await _closeChat(tester);
    expect(waveform, isNotEmpty);
    expect(waveform, everyElement((20 / 100 * 1024).round()));
  });
}

Future<void> _interrupt(WidgetTester tester) async {
  await _record(tester);
  await tester.pump(const Duration(seconds: 5));
  _recorder.interrupt();
  await _settle(tester);
  await tester.pump(const Duration(seconds: 5));
}

void _interruptionTests() {
  testWidgets('the recorder stops and the file, duration and buttons stay', (
    tester,
  ) async {
    await _interrupt(tester);

    expect(_recorder.recording, isFalse);
    expect(File(_recorder.path!).existsSync(), isTrue);
    expect(_composer.recordDurationWebNotifier.value, 5);
    expect(_iconButton(Assets.images.icSend.path), findsOneWidget);
    expect(_iconButton(Assets.images.icDeleteRecorderWeb.path), findsOneWidget);
    await _closeChat(tester);
  });

  testWidgets('Send gets the file recorded so far', (tester) async {
    await _interrupt(tester);
    String? path;

    unawaited(_composer.stopRecordWeb().then((value) => path = value));
    await _settle(tester);

    expect(path, _recorder.path);
    expect(File(path!).readAsBytesSync(), _recorder.wavBytes);
    await _closeChat(tester);
  });

  testWidgets('Cancel drops the file and the recording', (tester) async {
    await _interrupt(tester);

    unawaited(_composer.discardRecordWeb());
    await _settle(tester);

    expect(_temp.listSync(), isEmpty);
    expect(_composer.audioRecordStateNotifier.value, AudioRecordState.initial);
    await _closeChat(tester);
  });
}

String _snackBarText(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(of: find.byType(SnackBar), matching: find.byType(Text)),
    )
    .data!;

String _encoderMessage() => L10n.of(_context)!.audioEncoderNotSupportedMessage;

Future<void> _failToStart(WidgetTester tester) async {
  _recorder.startError = StateError('microphone busy');
  await _record(tester);
}

void _failureTests() {
  testWidgets('a busy microphone is not blamed on the encoder', (tester) async {
    await _failToStart(tester);

    expect(_snackBarText(tester), isNot(_encoderMessage()));
    expect(_composer.audioRecordStateNotifier.value, AudioRecordState.initial);
    await _closeChat(tester);
  });

  testWidgets('the cause is logged as an error', (tester) async {
    await _failToStart(tester);

    expect(
      Logs().outputEvents
          .where((event) => event.level == Level.error)
          .map((event) => '${event.title} ${event.exception}'),
      contains(contains('microphone busy')),
    );
    await _closeChat(tester);
  });

  testWidgets('the next activation records', (tester) async {
    await _failToStart(tester);
    _recorder.startError = null;

    unawaited(_composer.onTapRecorderWeb(context: _context));
    await _settle(tester);

    expect(_recorder.starts, 1);
    await _closeChat(tester);
  });

  testWidgets('an unsupported encoder says so', (tester) async {
    _recorder.encoderSupported = false;

    await _record(tester);

    expect(_snackBarText(tester), _encoderMessage());
    expect(_recorder.starts, 0);
    await _closeChat(tester);
  });
}

void main() {
  late RecordPlatform originalRecorder;
  late PathProviderPlatform originalPaths;

  setUp(() {
    PlatformInfos.isTestingForAndroid = true;
    _temp = Directory.systemTemp.createTempSync('tap_recording_test_');
    _recorder = FakeRecordPlatform();
    originalRecorder = RecordPlatform.instance;
    originalPaths = PathProviderPlatform.instance;
    RecordPlatform.instance = _recorder;
    _paths = FakePathProvider(_temp);
    PathProviderPlatform.instance = _paths;
    _composer = _Composer();
    Logs().outputEvents.clear();
  });

  tearDown(() {
    PlatformInfos.isTestingForAndroid = false;
    RecordPlatform.instance = originalRecorder;
    PathProviderPlatform.instance = originalPaths;
    _temp.deleteSync(recursive: true);
  });

  _startingTests();
  _holdOverlapTests();
  _waveformTests();
  group('when a call interrupts the recording', _interruptionTests);
  group('when the recorder cannot start', _failureTests);
}
