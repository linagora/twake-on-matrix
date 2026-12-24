import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/widgets/matrix.dart';

import '../../../../fake_client.dart';

const _main = MethodChannel('com.ryanheise.just_audio.methods');

class FakeAudioPlatform {
  final loads = <String>[];
  final _held = <String, Completer<Object?>>{};
  String? holdLoadOf;

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void install(Directory temp) {
    for (final name in [
      'com.ryanheise.audio_session',
      'com.ryanheise.av_audio_session',
    ]) {
      _messenger.setMockMethodCallHandler(
        MethodChannel(name),
        (call) async => call.method == 'setActive' ? true : null,
      );
    }
    _messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => temp.path,
    );
    _messenger.setMockMethodCallHandler(_main, (call) async {
      final id = (call.arguments as Map?)?['id'] as String?;
      if (call.method == 'init') _installPlayer(id!);
      if (call.method == 'disposePlayer') {
        _held
            .remove(id)
            ?.completeError(PlatformException(code: 'abort', message: 'abort'));
      }
      return <String, Object?>{};
    });
  }

  void _installPlayer(String id) {
    for (final kind in ['events', 'data']) {
      _messenger.setMockMethodCallHandler(
        MethodChannel('com.ryanheise.just_audio.$kind.$id'),
        (call) async => null,
      );
    }
    _messenger.setMockMethodCallHandler(
      MethodChannel('com.ryanheise.just_audio.methods.$id'),
      (call) async {
        if (call.method != 'load') return <String, Object?>{};
        final source = (call.arguments as Map)['audioSource'] as Map;
        final uri = _uriOf(source)!;
        loads.add(uri);
        if (holdLoadOf != null && uri.endsWith(holdLoadOf!)) {
          return (_held[id] = Completer<Object?>()).future;
        }
        Timer(const Duration(milliseconds: 5), () => _ready(id));
        return <String, Object?>{'duration': 1000000};
      },
    );
  }

  String? _uriOf(Map source) {
    final uri = source['uri'];
    if (uri is String) return uri;
    final children = source['children'];
    if (children is List && children.isNotEmpty) {
      return _uriOf(children.first as Map);
    }
    return null;
  }

  Future<void> _ready(String id) => _messenger.handlePlatformMessage(
    'com.ryanheise.just_audio.events.$id',
    const StandardMethodCodec().encodeSuccessEnvelope(<String, Object?>{
      'processingState': 3,
      'updateTime': DateTime.now().millisecondsSinceEpoch,
      'updatePosition': 0,
      'bufferedPosition': 0,
      'duration': 1000000,
      'currentIndex': 0,
    }),
    (_) {},
  );
}

class FakeMatrix extends Fake implements MatrixState {
  @override
  AudioPlayer audioPlayer = AudioPlayer();

  @override
  final voiceMessageEvent = ValueNotifier<Event?>(null);

  @override
  final currentAudioStatus = ValueNotifier(AudioPlayerStatus.notDownloaded);

  @override
  void setupAudioPlayerAutoDispose({VoidCallback? onCompleted}) {}

  @override
  void cancelAudioPlayerAutoDispose() {}

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      'FakeMatrix';
}

class CacheDatabase extends MockDatabase {
  Uint8List? cached;
  final removed = <String>[];

  @override
  Future<Uint8List?> getFile(Uri? mxcUri) async =>
      mxcUri?.scheme == 'cache' ? cached : null;

  @override
  Future<void> removeEvent(String? eventId, String? roomId) async {
    removed.add(eventId!);
  }
}

Room voiceRoom(CacheDatabase database) {
  final client = Client('voice-test', database: database)..accessToken = 't';
  return Room(id: '!r:example.org', client: client);
}

Event voiceEvent(
  Room room,
  String id, {
  EventStatus status = EventStatus.synced,
}) => Event(
  room: room,
  eventId: id,
  status: status,
  type: EventTypes.Message,
  senderId: '@me:example.org',
  originServerTs: DateTime(2026, 12, 18),
  content: {
    'msgtype': MessageTypes.Audio,
    'body': '$id.ogg',
    'filename': '$id.ogg',
    'url': 'mxc://x/$id',
  },
  unsigned: status.isSent ? null : {'transaction_id': 'txn-$id'},
);

Future<BuildContext> pumpHost(WidgetTester tester, {Widget? child}) async {
  late BuildContext context;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (c) {
            context = c;
            return child ?? const SizedBox();
          },
        ),
      ),
    ),
  );
  await tester.pump();
  return context;
}

Future<void> settleAudio(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 10));
  }
}
