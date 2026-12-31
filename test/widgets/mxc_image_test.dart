import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/data/memory/mxc_image_cache_manager.dart';
import 'package:twake_chat/data/model/media/download_file_response.dart';
import 'package:twake_chat/data/network/media/media_api.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/manager/storage_directory_manager.dart';
import 'package:twake_chat/utils/image_download_queue.dart';
import 'package:twake_chat/widgets/mxc_image.dart';

import '../fake_client.dart';

class _CountingQueue implements ImageDownloadQueue {
  final ImageDownloadQueue _queue = ImageDownloadQueue.forTesting();
  int acquired = 0;

  @override
  int get maxConcurrent => _queue.maxConcurrent;

  @override
  Duration get slotTimeout => _queue.slotTimeout;

  @override
  int get activeCount => _queue.activeCount;

  @override
  int get queuedCount => _queue.queuedCount;

  @override
  ImageDownloadTicket acquire() {
    acquired++;
    return _queue.acquire();
  }

  @override
  void release(ImageDownloadTicket ticket) => _queue.release(ticket);
}

class _FakeClient extends Fake implements Client {
  @override
  Uri? get homeserver => Uri.parse('https://example.org');
}

class _DownloadedImageEvent extends Event {
  _DownloadedImageEvent(Room room, this.downloaded, {this.fromServer = true})
    : super(
        type: EventTypes.Message,
        content: {
          'msgtype': MessageTypes.Image,
          'body': _imageFileName,
          'url': 'mxc://example.org/image',
          'info': {'mimetype': 'image/png', 'size': _pngBytes.length},
        },
        eventId: r'$image:example.org',
        senderId: '@bob:example.org',
        originServerTs: DateTime(2026),
        room: room,
      );

  final Uint8List downloaded;
  final bool fromServer;
  int downloads = 0;

  @override
  Future<MatrixFile> downloadAndDecryptAttachment({
    bool getThumbnail = false,
    Future<Uint8List> Function(Uri)? downloadCallback,
    bool fromLocalStoreOnly = false,
    bool skipScanner = false,
    void Function(int)? onDownloadProgress,
  }) async {
    downloads++;
    if (fromServer) onDownloadProgress?.call(downloaded.length);
    return MatrixFile(
      bytes: downloaded,
      name: _imageFileName,
      mimeType: 'image/png',
    );
  }
}

class _DownloadingMediaAPI implements MediaAPI {
  @override
  Future<DownloadFileResponse> downloadFileInfo({
    required Uri uriPath,
    required String savePath,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    await File(savePath).create(recursive: true);
    await File(savePath).writeAsBytes(_pngBytes);
    onReceiveProgress?.call(_pngBytes.length, _pngBytes.length);
    return DownloadFileResponse(
      statusCode: 200,
      requestOptions: RequestOptions(),
      savePath: savePath,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _imageFileName = 'image.png';

final _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FadeRobot {
  _FadeRobot(this.tester);

  final WidgetTester tester;

  static const placeholderKey = Key('placeholder');

  Finder get _image => find.byType(ClipRRect);

  double get imageOpacity => tester
      .widget<FadeTransition>(
        find.ancestor(of: _image, matching: find.byType(FadeTransition)).first,
      )
      .opacity
      .value;

  Finder get fadingChildren => find.descendant(
    of: find.byType(AnimatedSwitcher),
    matching: find.byType(FadeTransition),
  );

  double get placeholderOpacity => tester
      .widget<FadeTransition>(
        find
            .ancestor(
              of: find.byKey(placeholderKey),
              matching: find.byType(FadeTransition),
            )
            .first,
      )
      .opacity
      .value;

  Future<void> show(MxcImage image, {Client? client}) => tester.pumpWidget(
    ProviderScope(
      overrides: [activeMatrixClientProvider.overrideWithValue(client)],
      child: MaterialApp(home: image),
    ),
  );

  Future<void> showFromNetwork() {
    final httpClient = MockClient(
      (_) async => http.Response.bytes(_pngBytes, 200),
    );
    return http.runWithClient(() async {
      await show(
        _animatedImage(uri: Uri.parse('mxc://localhost/remote')),
        client: _FakeClient(),
      );
      await waitForLoad();
    }, () => httpClient);
  }

  Future<void> waitForLoad() async {
    for (var i = 0; i < 5 && _image.evaluate().isEmpty; i++) {
      await tester.pump();
    }
    expect(_image, findsOneWidget);
  }
}

MxcImage _animatedImage({
  Uri? uri,
  Event? event,
  String? cacheKey,
  ImageData? imageData,
}) => MxcImage(
  uri: uri,
  event: event,
  cacheKey: cacheKey,
  imageData: imageData,
  animated: true,
  isThumbnail: false,
  width: 40,
  height: 40,
  placeholder: (_) => const SizedBox(key: _FadeRobot.placeholderKey),
);

Future<void> _pumpHangingImage(WidgetTester tester) => tester.pumpWidget(
  ProviderScope(
    overrides: [activeMatrixClientProvider.overrideWithValue(_FakeClient())],
    child: MaterialApp(
      home: MxcImage(
        uri: Uri.parse('mxc://localhost/hang'),
        isThumbnail: false,
        width: 40,
        height: 40,
      ),
    ),
  ),
);

MockClient _neverAnsweringClient(List<String> events) =>
    MockClient.streaming((request, _) {
      final attempt = events.where((e) => e.startsWith('send')).length + 1;
      events.add('send $attempt');
      final response = Completer<http.StreamedResponse>();
      if (request case http.Abortable(:final abortTrigger?)) {
        abortTrigger.whenComplete(() {
          events.add('abort $attempt');
          response.completeError(http.RequestAbortedException(request.url));
        });
      }
      return response.future;
    });

void main() {
  late _CountingQueue queue;

  setUp(() {
    queue = _CountingQueue();
    ImageDownloadQueue.instance = queue;
  });

  tearDown(ImageDownloadQueue.resetInstance);

  testWidgets('MxcImage_whenNoActiveClient_loadsOnceWithoutRetrying', (
    tester,
  ) async {
    // Arrange
    await tester.pumpWidget(
      ProviderScope(
        overrides: [activeMatrixClientProvider.overrideWithValue(null)],
        child: MaterialApp(
          home: MxcImage(
            uri: Uri.parse('mxc://localhost/media'),
            width: 40,
            height: 40,
            placeholder: (_) => const SizedBox(key: Key('placeholder')),
          ),
        ),
      ),
    );

    // Act
    await tester.pump();
    await tester.pump();

    // Assert
    expect(queue.acquired, 1);
    expect(queue.activeCount, 0);
    expect(find.byKey(const Key('placeholder')), findsOneWidget);
  });

  testWidgets('MxcImage_whenFourDownloadsHang_stillLoadsAFifthImage', (
    tester,
  ) async {
    final httpClient = MockClient(
      (request) => request.url.path.contains('hang')
          ? Completer<http.Response>().future
          : Future.value(http.Response.bytes(_pngBytes, 200)),
    );

    await http.runWithClient(() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMatrixClientProvider.overrideWithValue(_FakeClient()),
          ],
          child: MaterialApp(
            home: Column(
              children: [
                for (final id in ['hang1', 'hang2', 'hang3', 'hang4', 'ok'])
                  MxcImage(
                    uri: Uri.parse('mxc://localhost/$id'),
                    isThumbnail: false,
                    width: 40,
                    height: 40,
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(ClipRRect), findsNothing);

      await tester.pump(const Duration(minutes: 1));
      await tester.pump();

      expect(find.byType(ClipRRect), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    }, () => httpClient);
  });

  testWidgets('MxcImage_whenTheServerNeverAnswers_givesUpAfterOneRetry', (
    tester,
  ) async {
    var requests = 0;
    final httpClient = MockClient((_) {
      requests++;
      return Completer<http.Response>().future;
    });

    await http.runWithClient(() async {
      await _pumpHangingImage(tester);
      await tester.pump();
      await tester.pump();
      expect(requests, 1);

      await tester.pump(const Duration(seconds: 31));
      await tester.pump();
      expect(requests, 2);

      await tester.pump(const Duration(minutes: 5));
      expect(requests, 2);
      expect(queue.activeCount, 0);

      await tester.pumpWidget(const SizedBox());
    }, () => httpClient);
  });

  testWidgets('MxcImage_whenADownloadTimesOut_abortsItBeforeTheRetry', (
    tester,
  ) async {
    final events = <String>[];
    final httpClient = _neverAnsweringClient(events);

    await http.runWithClient(() async {
      await _pumpHangingImage(tester);
      await tester.pump();
      await tester.pump();
      expect(events, ['send 1']);

      await tester.pump(const Duration(seconds: 31));
      await tester.pump();
      expect(events, ['send 1', 'abort 1', 'send 2']);

      await tester.pump(const Duration(seconds: 31));
      await tester.pump();
      expect(events, ['send 1', 'abort 1', 'send 2', 'abort 2']);

      await tester.pumpWidget(const SizedBox());
    }, () => httpClient);
  });

  testWidgets('MxcImage_whenDisposedMidDownload_abortsIt', (tester) async {
    final events = <String>[];
    final httpClient = _neverAnsweringClient(events);

    await http.runWithClient(() async {
      await _pumpHangingImage(tester);
      await tester.pump();
      await tester.pump();
      expect(events, ['send 1']);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(events, ['send 1', 'abort 1']);

      await tester.pump(const Duration(minutes: 1));
      expect(events, ['send 1', 'abort 1']);
      expect(queue.activeCount, 0);
    }, () => httpClient);
  });

  testWidgets('MxcImage_whenAStillThumbnailIsAllowed_asksForItsSize', (
    tester,
  ) async {
    final requested = <Uri>[];
    final heavyJpeg = Uint8List(200 * 1024)..setAll(0, [0xFF, 0xD8]);
    final httpClient = MockClient((request) async {
      requested.add(request.url);
      return http.Response.bytes(
        request.url.path.contains('thumbnail') ? _pngBytes : heavyJpeg,
        200,
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMatrixClientProvider.overrideWithValue(_FakeClient()),
          ],
          child: MaterialApp(
            home: MxcImage(
              uri: Uri.parse('mxc://localhost/avatar'),
              isThumbnail: false,
              stillThumbnailSize: 240,
              width: 40,
              height: 40,
            ),
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }

      expect(requested, hasLength(2));
      expect(requested.last.queryParameters, containsPair('width', '240'));
      expect(requested.last.queryParameters, containsPair('method', 'scale'));
      expect(find.byType(ClipRRect), findsOneWidget);
    }, () => httpClient);
  });

  testWidgets('MxcImage_whenTheStillThumbnailNeverComes_showsTheOriginal', (
    tester,
  ) async {
    final requested = <String>[];
    final aborted = <String>[];
    // Decoders ignore what follows the end of a PNG.
    final heavyPng = Uint8List(200 * 1024)..setAll(0, _pngBytes);
    final httpClient = MockClient.streaming((request, _) {
      final name = request.url.path.contains('thumbnail')
          ? 'thumbnail'
          : 'original';
      requested.add(name);
      (request as http.AbortableRequest).abortTrigger!.then(
        (_) => aborted.add(name),
      );
      return name == 'thumbnail'
          ? Completer<http.StreamedResponse>().future
          : Future.value(
              http.StreamedResponse(
                Stream.value(heavyPng),
                200,
                contentLength: heavyPng.length,
              ),
            );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMatrixClientProvider.overrideWithValue(_FakeClient()),
          ],
          child: MaterialApp(
            home: MxcImage(
              uri: Uri.parse('mxc://localhost/avatar'),
              isThumbnail: false,
              stillThumbnailSize: 240,
              width: 40,
              height: 40,
            ),
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }
      expect(requested, ['original', 'thumbnail']);
      expect(aborted, isEmpty);

      await tester.pump(const Duration(seconds: 11));
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }

      expect(requested, ['original', 'thumbnail', 'original']);
      // The others end with the download, once the image is there.
      expect(aborted.first, 'thumbnail');

      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    }, () => httpClient);
  });

  group('MxcImage shared downloads', () {
    Future<void> showAvatars(WidgetTester tester, int count) =>
        tester.pumpWidget(
          ProviderScope(
            overrides: [
              activeMatrixClientProvider.overrideWithValue(_FakeClient()),
            ],
            child: MaterialApp(
              home: Column(
                children: [
                  for (var i = 0; i < count; i++)
                    MxcImage(
                      key: ValueKey(i),
                      uri: Uri.parse('mxc://localhost/shared'),
                      cacheKey: 'mxc://localhost/shared',
                      isThumbnail: false,
                      width: 40,
                      height: 40,
                    ),
                ],
              ),
            ),
          ),
        );

    setUp(MxcImageCacheManager.instance.clear);
    tearDown(MxcImageCacheManager.instance.clear);

    testWidgets('MxcImage_whenTenShowTheSameImage_downloadsItOnce', (
      tester,
    ) async {
      var requests = 0;
      final httpClient = MockClient((_) async {
        requests++;
        return http.Response.bytes(_pngBytes, 200);
      });

      await http.runWithClient(() async {
        await showAvatars(tester, 10);
        for (var i = 0; i < 10; i++) {
          await tester.pump();
        }

        expect(requests, 1);
        expect(find.byType(ClipRRect), findsNWidgets(10));
        expect(queue.activeCount, 0);
      }, () => httpClient);
    });

    testWidgets('MxcImage_whenASharedDownloadFails_sharesTheRetryToo', (
      tester,
    ) async {
      var requests = 0;
      final httpClient = MockClient((_) async {
        requests++;
        return requests == 1
            ? http.Response('', 500)
            : http.Response.bytes(_pngBytes, 200);
      });

      await http.runWithClient(() async {
        await showAvatars(tester, 2);
        for (var i = 0; i < 10; i++) {
          await tester.pump();
        }

        expect(requests, 2);
        expect(find.byType(ClipRRect), findsNWidgets(2));
        expect(queue.activeCount, 0);
      }, () => httpClient);
    });

    testWidgets('MxcImage_whenOneOfTwoIsDisposed_keepsTheSharedDownload', (
      tester,
    ) async {
      final events = <String>[];
      final httpClient = _neverAnsweringClient(events);

      await http.runWithClient(() async {
        await showAvatars(tester, 2);
        await tester.pump();
        await tester.pump();
        expect(events, ['send 1']);

        await showAvatars(tester, 1);
        await tester.pump();
        expect(events, ['send 1']);

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(events, ['send 1', 'abort 1']);
        await tester.pump(const Duration(minutes: 1));
      }, () => httpClient);
    });

    testWidgets('MxcImage_whenShownAgainAfterAnAbort_startsANewDownload', (
      tester,
    ) async {
      final events = <String>[];
      final httpClient = _neverAnsweringClient(events);

      await http.runWithClient(() async {
        await showAvatars(tester, 1);
        await tester.pump();
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
        await showAvatars(tester, 1);
        await tester.pump();
        await tester.pump();

        expect(events, containsAllInOrder(['send 1', 'abort 1', 'send 2']));

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 1));
      }, () => httpClient);
    });
  });

  group('MxcImage fade', () {
    const cacheKey = 'mxc://localhost/cached';

    tearDown(MxcImageCacheManager.instance.clear);

    testWidgets('MxcImage_whenImageIsInMemoryCache_showsAtOnce', (
      tester,
    ) async {
      final robot = _FadeRobot(tester);
      MxcImageCacheManager.instance.cacheImage(cacheKey, _pngBytes);

      await robot.show(
        _animatedImage(uri: Uri.parse(cacheKey), cacheKey: cacheKey),
      );
      await robot.waitForLoad();

      expect(robot.imageOpacity, 1);
      expect(find.byKey(_FadeRobot.placeholderKey), findsNothing);
    });

    testWidgets('MxcImage_whenBytesAreGiven_showsAtOnce', (tester) async {
      final robot = _FadeRobot(tester);

      await robot.show(_animatedImage(imageData: _pngBytes));
      await robot.waitForLoad();

      expect(robot.imageOpacity, 1);
    });

    testWidgets(
      'MxcImage_whenImageComesFromNetwork_fadesInOverTheMotionToken',
      (tester) async {
        final robot = _FadeRobot(tester);
        await robot.showFromNetwork();

        expect(robot.imageOpacity, lessThan(1));

        expect(find.byKey(_FadeRobot.placeholderKey), findsOneWidget);

        await tester.pump(TwakeThemes.animationDuration);

        expect(robot.imageOpacity, 1);

        await tester.pumpAndSettle();

        expect(find.byKey(_FadeRobot.placeholderKey), findsNothing);
      },
    );

    testWidgets(
      'MxcImage_whenBytesAreGiven_fadesThePlaceholderOutOverTheMotionToken',
      (tester) async {
        final robot = _FadeRobot(tester);

        await robot.show(_animatedImage(imageData: _pngBytes));
        await robot.waitForLoad();
        await tester.pump(TwakeThemes.animationDuration * 0.25);

        expect(robot.imageOpacity, 1);
        expect(robot.placeholderOpacity, closeTo(0.75, 0.01));

        expect(robot.fadingChildren, findsNWidgets(2));

        await tester.pump(TwakeThemes.animationDuration * 0.75);

        expect(robot.placeholderOpacity, 0);

        await tester.pumpAndSettle();

        expect(robot.fadingChildren, findsOneWidget);
      },
    );

    testWidgets(
      'MxcImage_whenImageComesFromNetwork_fadesInAlongTheMotionCurve',
      (tester) async {
        final robot = _FadeRobot(tester);
        await robot.showFromNetwork();
        await tester.pump(TwakeThemes.animationDuration * 0.25);

        expect(
          robot.imageOpacity,
          closeTo(TwakeThemes.animationCurve.transform(0.25), 0.01),
        );
      },
    );

    testWidgets('MxcImage_whenClosedBeforeNetworkAnswers_endsWithoutError', (
      tester,
    ) async {
      final robot = _FadeRobot(tester);
      final response = Completer<http.Response>();
      final httpClient = MockClient((_) => response.future);

      await http.runWithClient(() async {
        await robot.show(
          _animatedImage(uri: Uri.parse('mxc://localhost/slow')),
          client: _FakeClient(),
        );
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
        response.complete(http.Response.bytes(_pngBytes, 200));
        await tester.pumpAndSettle();
      }, () => httpClient);

      expect(tester.takeException(), isNull);
      expect(queue.activeCount, 0);
    });
  });

  group('MxcImage fade for a room event', () {
    const pathProviderChannel = MethodChannel(
      'plugins.flutter.io/path_provider',
    );
    late Room room;
    late Directory tempDir;

    setUpAll(() async {
      room = Room(id: '!room:example.org', client: await getClient());
    });

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('mxc_image_test');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            pathProviderChannel,
            (_) async => tempDir.path,
          );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, null);
      tempDir.deleteSync(recursive: true);
    });

    Future<void> showAndLoad(WidgetTester tester, Event event) =>
        tester.runAsync(() async {
          await _FadeRobot(tester).show(_animatedImage(event: event));
          for (
            var i = 0;
            i < 50 && find.byType(ClipRRect).evaluate().isEmpty;
            i++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            await tester.pump();
          }
        });

    testWidgets(
      'MxcImage_whenEventImageIsDownloaded_fadesInOverTheMotionToken',
      (tester) async {
        final robot = _FadeRobot(tester);
        final event = _DownloadedImageEvent(room, _pngBytes);

        await showAndLoad(tester, event);

        expect(event.downloads, 1);
        expect(find.byType(ClipRRect), findsOneWidget);
        expect(robot.imageOpacity, lessThan(1));

        await tester.pump(TwakeThemes.animationDuration);

        expect(robot.imageOpacity, 1);
      },
    );

    testWidgets(
      'MxcImage_whenEventImageIsDownloadedToTheDevice_fadesInOverTheMotionToken',
      (tester) async {
        final robot = _FadeRobot(tester);
        final event = _DownloadedImageEvent(room, _pngBytes);
        getIt.registerSingleton<MediaAPI>(_DownloadingMediaAPI());
        addTearDown(getIt.unregister<MediaAPI>);

        await showAndLoad(tester, event);

        expect(event.downloads, 0);
        expect(find.byType(ClipRRect), findsOneWidget);
        expect(robot.imageOpacity, lessThan(1));

        await tester.pump(TwakeThemes.animationDuration);

        expect(robot.imageOpacity, 1);
      },
    );

    testWidgets('MxcImage_whenEventImageIsInTheMediaStore_showsAtOnce', (
      tester,
    ) async {
      final robot = _FadeRobot(tester);
      final event = _DownloadedImageEvent(room, _pngBytes, fromServer: false);

      await showAndLoad(tester, event);

      expect(event.downloads, 1);
      expect(find.byType(ClipRRect), findsOneWidget);
      expect(robot.imageOpacity, 1);
    });

    testWidgets('MxcImage_whenEventImageIsOnDevice_showsAtOnce', (
      tester,
    ) async {
      final robot = _FadeRobot(tester);
      final event = _DownloadedImageEvent(room, _pngBytes);
      await tester.runAsync(() async {
        final path = await StorageDirectoryManager.instance
            .getFilePathInAppDownloads(
              eventId: event.eventId,
              fileName: _imageFileName,
            );
        await File(path).create(recursive: true);
        await File(path).writeAsBytes(_pngBytes);
      });

      await showAndLoad(tester, event);

      expect(event.downloads, 0);
      expect(find.byType(ClipRRect), findsOneWidget);
      expect(robot.imageOpacity, 1);
    });
  });
}
