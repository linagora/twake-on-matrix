import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import 'support/receive_sharing_intent_harness.dart';

/// Need (PR #4081): the app is closed and the user shares to Twake Chat. The
/// app opens on the chat picker with what was shared. At cold start the chat
/// list asks to process the share once the rooms are loaded, and that may
/// happen before the setup has read the initial share.
class _FakeIntent extends ReceiveSharingIntent {
  _FakeIntent(this._initial, {this.fails = false});

  final List<SharedMediaFile> _initial;
  final bool fails;

  @override
  Future<List<SharedMediaFile>> getInitialMedia() async {
    if (fails) throw StateError('initial media unavailable');
    return List.of(_initial);
  }

  @override
  Stream<List<SharedMediaFile>> getMediaStream() => const Stream.empty();

  @override
  Future<dynamic> reset() async {}
}

const _timeout = Duration(seconds: 5);

void main() {
  late FakeMatrixState matrix;
  late SharingHostState host;

  setUp(() {
    mockAppLinksChannels();
    PlatformInfos.isTestingForIOS = true;
    matrix = FakeMatrixState();
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
    }
  });

  tearDown(() {
    PlatformInfos.isTestingForIOS = false;
    getIt.unregister<ResponsiveUtils>();
  });

  Future<void> open(
    WidgetTester tester,
    List<SharedMediaFile> initial, {
    bool fails = false,
  }) async {
    ReceiveSharingIntent.instance = _FakeIntent(initial, fails: fails);
    host = await pumpSharingHost(tester, matrix);
  }

  /// The chat list asks first, the setup then reads the initial share.
  Future<void> processingAskedFirst(WidgetTester tester) async {
    late Future<void> processing;
    await tester.runAsync(() async {
      processing = host.processCachedSharingIntents();
      await host.setupSharingIntentStreams();
    });
    await tester.pump();
    await tester.runAsync(() => processing.timeout(_timeout));
    await tester.pump();
  }

  Future<void> setupThenProcess(WidgetTester tester, {int times = 1}) async {
    await tester.runAsync(() async {
      await host.setupSharingIntentStreams();
      for (var i = 0; i < times; i++) {
        await host.processCachedSharingIntents().timeout(_timeout);
      }
    });
    await tester.pump();
  }

  Future<SharedMediaFile> sharedFile(WidgetTester tester) async {
    final file = File('${Directory.systemTemp.path}/cold_start_share.txt');
    await tester.runAsync(() => file.writeAsString('hello'));
    addTearDown(() => file.existsSync() ? file.deleteSync() : null);
    return SharedMediaFile(path: file.path, type: SharedMediaType.file);
  }

  final sharedText = SharedMediaFile(
    path: 'look at this',
    type: SharedMediaType.text,
    mimeType: 'text/plain',
  );

  group('processing asked before the setup has read the initial share', () {
    testWidgets('a file shared to the closed app reaches the picker', (
      tester,
    ) async {
      await open(tester, [await sharedFile(tester)]);

      await processingAskedFirst(tester);

      expect(matrix.shareContentList, hasLength(1));
    });

    testWidgets('a text shared to the closed app reaches the picker', (
      tester,
    ) async {
      await open(tester, [sharedText]);

      await processingAskedFirst(tester);

      expect(matrix.shareContent, {
        'msgtype': 'm.text',
        'body': 'look at this',
      });
    });

    testWidgets('no initial share: the processing ends, nothing is shared', (
      tester,
    ) async {
      await open(tester, const []);

      await processingAskedFirst(tester);

      expect(matrix.handed, isEmpty);
    });

    testWidgets('the setup fails: the processing still ends', (tester) async {
      await open(tester, const [], fails: true);

      await processingAskedFirst(tester);

      expect(matrix.handed, isEmpty);
    });
  });

  group('setup finished before the processing', () {
    testWidgets('a file shared to the closed app reaches the picker', (
      tester,
    ) async {
      await open(tester, [await sharedFile(tester)]);

      await setupThenProcess(tester);

      expect(matrix.shareContentList, hasLength(1));
    });

    testWidgets('the share is handled once when the processing runs twice', (
      tester,
    ) async {
      await open(tester, [sharedText]);

      await setupThenProcess(tester, times: 2);

      expect(matrix.handed, hasLength(1));
    });
  });
}
