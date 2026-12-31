import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/presentation/model/chat/chat_router_input_argument.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../../utils/share_test_support.dart';
import 'support/receive_sharing_intent_harness.dart';

class _FakeIntent extends ReceiveSharingIntent {
  _FakeIntent(
    this._initial, {
    this.fails = false,
    this.live = const Stream.empty(),
    this.gate,
  });

  final List<SharedMediaFile> _initial;
  final bool fails;

  final Stream<List<SharedMediaFile>> live;

  final Future<void>? gate;

  @override
  Future<List<SharedMediaFile>> getInitialMedia() async {
    await gate;
    if (fails) throw StateError('initial media unavailable');
    return List.of(_initial);
  }

  @override
  Stream<List<SharedMediaFile>> getMediaStream() => live;

  @override
  Future<dynamic> reset() async {}
}

class _SignedInMatrixState extends FakeMatrixState {
  _SignedInMatrixState(this.account);

  final Client account;

  @override
  List<Client> get accountClients => [account];

  @override
  Client? get clientOrNull => account;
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
    Stream<List<SharedMediaFile>> live = const Stream.empty(),
    Future<void>? gate,
  }) async {
    ReceiveSharingIntent.instance = _FakeIntent(
      initial,
      fails: fails,
      live: live,
      gate: gate,
    );
    host = await pumpSharingHost(tester, matrix);
  }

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

    testWidgets('the setup never runs: the processing ends after 10 s', (
      tester,
    ) async {
      await open(tester, const []);
      var done = false;

      unawaited(host.processCachedSharingIntents().then((_) => done = true));
      await tester.pump(const Duration(seconds: 9));
      final doneAfterNineSeconds = done;
      await tester.pump(const Duration(seconds: 2));

      expect(doneAfterNineSeconds, isFalse);
      expect(done, isTrue);
    });

    testWidgets('the setup fails: the processing still ends', (tester) async {
      await open(tester, const [], fails: true);

      await processingAskedFirst(tester);

      expect(matrix.handed, isEmpty);
    });
  });

  group('a share that arrives while the processing waits for the setup', () {
    testWidgets('a live share is still pending when the setup ends with no '
        'initial share', (tester) async {
      final live = StreamController<List<SharedMediaFile>>();
      addTearDown(live.close);
      final release = (await tester.runAsync(() async => Completer<void>()))!;
      await open(tester, const [], live: live.stream, gate: release.future);

      late Future<void> processing;
      await tester.runAsync(() async {
        processing = host.processCachedSharingIntents();
        final setup = host.setupSharingIntentStreams();
        live.add([sharedText]);
        await pumpEventQueue();
        release.complete();
        await setup.timeout(_timeout);
      });
      await tester.pump();
      await tester.runAsync(() => processing.timeout(_timeout));
      await tester.pump();

      expect(matrix.shareContent, {
        'msgtype': 'm.text',
        'body': 'look at this',
      });
    });

    testWidgets('what was left pending before the processing is cleared', (
      tester,
    ) async {
      matrix.shareContent = {'msgtype': 'm.text', 'body': 'cancelled'};
      await open(tester, const []);

      await processingAskedFirst(tester);

      expect(matrix.shareContent, isNull);
    });
  });

  group('the initial share is read after the processing gave up waiting', () {
    Future<void> initialShareReadAfterTenSeconds(
      WidgetTester tester,
      SharedMediaFile share,
    ) async {
      final release = (await tester.runAsync(() async => Completer<void>()))!;
      await open(tester, [share], gate: release.future);

      late Future<void> setup;
      await tester.runAsync(() async {
        setup = host.setupSharingIntentStreams();
      });
      unawaited(host.processCachedSharingIntents());
      await tester.pump(const Duration(seconds: 11));
      await tester.runAsync(() async {
        release.complete();
        await setup.timeout(_timeout);
        await pumpEventQueue();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
    }

    testWidgets('a big file copied at cold start is still shared in this '
        'run', (tester) async {
      await initialShareReadAfterTenSeconds(tester, await sharedFile(tester));

      expect(matrix.shareContentList, hasLength(1));
    });

    testWidgets('a text read after the wait is still shared in this run', (
      tester,
    ) async {
      await initialShareReadAfterTenSeconds(tester, sharedText);

      expect(matrix.shareContent, {
        'msgtype': 'm.text',
        'body': 'look at this',
      });
    });

    const newer = {'msgtype': 'm.text', 'body': 'shared just now'};

    Future<void> liveShareBeforeTheSetupEnds(
      WidgetTester tester,
      List<SharedMediaFile> initial,
    ) async {
      final live = StreamController<List<SharedMediaFile>>();
      addTearDown(live.close);
      final release = (await tester.runAsync(() async => Completer<void>()))!;
      await open(tester, initial, live: live.stream, gate: release.future);

      late Future<void> setup;
      await tester.runAsync(() async {
        setup = host.setupSharingIntentStreams();
      });
      unawaited(host.processCachedSharingIntents());
      await tester.pump(const Duration(seconds: 11));
      await tester.runAsync(() async {
        live.add([
          SharedMediaFile(
            path: 'shared just now',
            type: SharedMediaType.text,
            mimeType: 'text/plain',
          ),
        ]);
        await pumpEventQueue();
      });
      expect(matrix.shareContent, newer);
      await tester.runAsync(() async {
        release.complete();
        await setup.timeout(_timeout);
        await pumpEventQueue();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
    }

    testWidgets('a live share received after the wait is still pending when '
        'the setup ends with no initial share', (tester) async {
      await liveShareBeforeTheSetupEnds(tester, const []);

      expect(matrix.shareContent, newer);
    });

    testWidgets('a live share received after the wait is not replaced by an '
        'older initial text', (tester) async {
      await liveShareBeforeTheSetupEnds(tester, [sharedText]);

      expect(matrix.shareContent, newer);
    });

    testWidgets('a live share received after the wait is not joined by an '
        'older initial file', (tester) async {
      await liveShareBeforeTheSetupEnds(tester, [await sharedFile(tester)]);

      expect(matrix.shareContent, newer);
      expect(matrix.shareContentList, isEmpty);
    });
  });

  testWidgets('a live share received before the first sync wins over an older '
      'initial share read after it, with its file and its chat', (
    tester,
  ) async {
    final account = FakeAccount('@alice:example.org');
    addRecordingRoom(account, '!older:example.org');
    addRecordingRoom(account, '!newer:example.org');
    final signedIn = _SignedInMatrixState(account)..waitForFirstSync = false;
    matrix = signedIn;

    String? pickedId;
    final messenger = tester.binding.defaultBinaryMessenger;
    const targets = MethodChannel('twake.chat/share_targets');
    const storage = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    messenger.setMockMethodCallHandler(targets, (_) async {
      final id = pickedId;
      pickedId = null;
      return id;
    });
    messenger.setMockMethodCallHandler(storage, (_) async => null);
    TwakeApp.router.go('/rooms');
    addTearDown(() {
      messenger.setMockMethodCallHandler(targets, null);
      messenger.setMockMethodCallHandler(storage, null);
      TwakeApp.router.go('/');
    });

    Future<SharedMediaFile> fileNamed(String name) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('share'),
      ))!;
      addTearDown(() => directory.deleteSync(recursive: true));
      final file = File('${directory.path}/$name');
      await tester.runAsync(() => file.writeAsString(name));
      return SharedMediaFile(path: file.path, type: SharedMediaType.file);
    }

    final older = await fileNamed('older.txt');
    final newer = await fileNamed('newer.txt');
    final live = StreamController<List<SharedMediaFile>>();
    addTearDown(live.close);
    final release = (await tester.runAsync(() async => Completer<void>()))!;
    await open(tester, [older], live: live.stream, gate: release.future);

    await tester.runAsync(() async {
      pickedId = '!older:example.org ${account.userID}';
      final setup = host.setupSharingIntentStreams();
      pickedId = '!newer:example.org ${account.userID}';
      live.add([newer]);
      await pumpEventQueue();
      release.complete();
      await setup.timeout(_timeout);
      signedIn.waitForFirstSync = true;
      await host.processCachedSharingIntents().timeout(_timeout);
    });
    await tester.pump();

    final opened = TwakeApp.router.routeInformationProvider.value;
    expect(Uri.decodeComponent(opened.uri.path), '/rooms/!newer:example.org');
    final argument = (opened.state as dynamic).extra as ChatRouterInputArgument;
    expect((argument.data as List).map((f) => (f as MatrixFile).name), [
      'newer.txt',
    ]);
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
