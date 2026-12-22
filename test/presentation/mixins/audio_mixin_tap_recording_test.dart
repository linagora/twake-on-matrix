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

void main() {
  late Directory temp;
  late FakeRecordPlatform recorder;
  late RecordPlatform originalRecorder;
  late PathProviderPlatform originalPaths;
  late _Composer composer;
  late BuildContext context;

  setUp(() {
    PlatformInfos.isTestingForAndroid = true;
    temp = Directory.systemTemp.createTempSync('tap_recording_test_');
    recorder = FakeRecordPlatform();
    originalRecorder = RecordPlatform.instance;
    originalPaths = PathProviderPlatform.instance;
    RecordPlatform.instance = recorder;
    PathProviderPlatform.instance = FakePathProvider(temp.path);
    composer = _Composer();
    Logs().outputEvents.clear();
  });

  tearDown(() {
    PlatformInfos.isTestingForAndroid = false;
    RecordPlatform.instance = originalRecorder;
    PathProviderPlatform.instance = originalPaths;
    temp.deleteSync(recursive: true);
  });

  Future<void> pumpChat(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (ctx) {
            context = ctx;
            return ChatInputRowSendBtn(
              inputText: ValueNotifier(''),
              onTap: () {},
              audioRecordStateNotifier: composer.audioRecordStateNotifier,
              onFinishRecorderWeb: () {},
              onDeleteRecorderWeb: () {},
            );
          },
        ),
      ),
    ),
  );

  Future<void> closeChat(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    composer.disposeAudioMixin();
    await _settle(tester);
  }

  Future<void> record(WidgetTester tester) async {
    await pumpChat(tester);
    unawaited(composer.onTapRecorderWeb(context: context));
    await _settle(tester);
  }

  testWidgets('two quick activations start one recording', (tester) async {
    recorder.permissionGate = Completer<void>();
    await pumpChat(tester);

    unawaited(composer.onTapRecorderWeb(context: context));
    unawaited(composer.onTapRecorderWeb(context: context));
    recorder.permissionGate!.complete();
    await _settle(tester);

    expect(recorder.starts, 1);
    await closeChat(tester);
  });

  for (final (wait, gate) in [
    (
      'the permission answer',
      (FakeRecordPlatform r, Completer<void> c) => r.permissionGate = c,
    ),
    (
      'the encoder check',
      (FakeRecordPlatform r, Completer<void> c) => r.encoderGate = c,
    ),
  ]) {
    testWidgets('closing the chat while waiting for $wait neither throws nor '
        'starts a recording', (tester) async {
      final answer = Completer<void>();
      gate(recorder, answer);
      await pumpChat(tester);
      Object? error;
      unawaited(
        composer
            .onTapRecorderWeb(context: context)
            .catchError((Object e) => error = e),
      );
      await tester.pump();

      await closeChat(tester);
      answer.complete();
      await _settle(tester);

      expect(error, isNull);
      expect(tester.takeException(), isNull);
      expect(recorder.starts, 0);
      expect(temp.listSync(), isEmpty);
    });
  }

  group('when a call interrupts the recording', () {
    Future<void> interrupt(WidgetTester tester) async {
      await record(tester);
      await tester.pump(const Duration(seconds: 5));
      recorder.interrupt();
      await _settle(tester);
      await tester.pump(const Duration(seconds: 5));
    }

    testWidgets('the recorder stops and the file, duration and buttons stay', (
      tester,
    ) async {
      await interrupt(tester);

      expect(recorder.recording, isFalse);
      expect(File(recorder.path!).existsSync(), isTrue);
      expect(composer.recordDurationWebNotifier.value, 5);
      expect(_iconButton(Assets.images.icSend.path), findsOneWidget);
      expect(
        _iconButton(Assets.images.icDeleteRecorderWeb.path),
        findsOneWidget,
      );
      await closeChat(tester);
    });

    testWidgets('Send gets the file recorded so far', (tester) async {
      await interrupt(tester);
      String? path;

      unawaited(composer.stopRecordWeb().then((value) => path = value));
      await _settle(tester);

      expect(path, recorder.path);
      expect(File(path!).readAsBytesSync(), recorder.wavBytes);
      await closeChat(tester);
    });

    testWidgets('Cancel drops the file and the recording', (tester) async {
      await interrupt(tester);

      unawaited(composer.discardRecordWeb());
      await _settle(tester);

      expect(temp.listSync(), isEmpty);
      expect(composer.audioRecordStateNotifier.value, AudioRecordState.initial);
      await closeChat(tester);
    });
  });

  group('when the recorder cannot start', () {
    String snackBarText(WidgetTester tester) => tester
        .widget<Text>(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.byType(Text),
          ),
        )
        .data!;

    String encoderMessage() =>
        L10n.of(context)!.audioEncoderNotSupportedMessage;

    testWidgets('a busy microphone is not blamed on the encoder', (
      tester,
    ) async {
      recorder.startError = StateError('microphone busy');

      await record(tester);

      expect(snackBarText(tester), isNot(encoderMessage()));
      expect(composer.audioRecordStateNotifier.value, AudioRecordState.initial);
      await closeChat(tester);
    });

    testWidgets('the cause is logged as an error', (tester) async {
      recorder.startError = StateError('microphone busy');

      await record(tester);

      expect(
        Logs().outputEvents
            .where((event) => event.level == Level.error)
            .map((event) => '${event.title} ${event.exception}'),
        contains(contains('microphone busy')),
      );
      await closeChat(tester);
    });

    testWidgets('the next activation records', (tester) async {
      recorder.startError = StateError('microphone busy');
      await record(tester);
      recorder.startError = null;

      unawaited(composer.onTapRecorderWeb(context: context));
      await _settle(tester);

      expect(recorder.starts, 1);
      await closeChat(tester);
    });

    testWidgets('an unsupported encoder says so', (tester) async {
      recorder.encoderSupported = false;

      await record(tester);

      expect(snackBarText(tester), encoderMessage());
      expect(recorder.starts, 0);
      await closeChat(tester);
    });
  });
}
