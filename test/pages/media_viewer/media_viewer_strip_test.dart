import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dartz/dartz.dart' hide State;
import 'package:dio/dio.dart';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/usecase/room/download_media_file_interactor.dart';
import 'package:twake_chat/pages/image_viewer/image_viewer.dart';
import 'package:twake_chat/pages/media_viewer/media_viewer.dart';
import 'package:twake_chat/pages/media_viewer/media_viewer_view.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/image_download_queue.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/mxc_image.dart';

class _FakeRoom extends Fake implements Room {
  @override
  String get id => '!room:server';

  @override
  Event? get lastEvent => null;
}

class _StripController extends MediaViewerController {
  _StripController(List<Event> events) {
    mediaEvents = events;
    pageController = PageController();
    currentPage.value = -1;
  }
}

Event _fileEvent(
  String eventId, {
  Size? resolution,
  EventStatus status = EventStatus.synced,
}) => Event(
  status: status,
  content: {
    'msgtype': MessageTypes.File,
    'body': '$eventId.bin',
    'url': 'mxc://server/$eventId',
    if (resolution != null)
      'info': {'w': resolution.width.toInt(), 'h': resolution.height.toInt()},
  },
  type: EventTypes.Message,
  eventId: eventId,
  senderId: '@alice:server',
  originServerTs: DateTime(2026),
  room: _FakeRoom(),
);

Future<void> _pumpStrip(WidgetTester tester, List<Event> events) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final controller = _StripController(events);
  addTearDown(controller.pageController.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [activeMatrixClientProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: Scaffold(body: MediaViewerView(controller: controller)),
      ),
    ),
  );
}

Finder _thumbnailFinder(String eventId) => find.byWidgetPredicate(
  (widget) => widget is MxcImage && widget.event?.eventId == eventId,
);

MxcImage _thumbnailOf(WidgetTester tester, String eventId) =>
    tester.widget<MxcImage>(_thumbnailFinder(eventId));

Future<Uint8List> _png(Size size) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(Offset.zero & size, Paint());
  final image = await recorder.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

Future<Event> _loadableEvent(
  WidgetTester tester,
  String eventId,
  Size resolution,
) async {
  final event = _fileEvent(
    eventId,
    resolution: resolution,
    status: EventStatus.sending,
  );
  final bytes = (await tester.runAsync(() => _png(resolution)))!;
  event.room.sendingFilePlaceholders[eventId] = MatrixImageFile(
    bytes: bytes,
    name: '$eventId.png',
    mimeType: 'image/png',
  );
  addTearDown(() => event.room.sendingFilePlaceholders.remove(eventId));
  return event;
}

Size? _decodedSizeOf(WidgetTester tester, String eventId) {
  final image = tester
      .widget<RawImage>(
        find.descendant(
          of: _thumbnailFinder(eventId),
          matching: find.byType(RawImage),
        ),
      )
      .image;
  return image == null
      ? null
      : Size(image.width.toDouble(), image.height.toDouble());
}

class _IdleDownloadInteractor extends Fake
    implements DownloadMediaFileInteractor {
  @override
  Stream<Either<Failure, Success>> execute({
    required Event event,
    bool getThumbnail = false,
    StreamController<int>? downloadProgressStreamController,
    ProgressCallback? progressCallback,
    CancelToken? cancelToken,
  }) => const Stream.empty();
}

Event _imageEvent(String eventId) => Event(
  content: {
    'msgtype': MessageTypes.Image,
    'body': '$eventId.png',
    'url': 'mxc://server/$eventId',
  },
  type: EventTypes.Message,
  eventId: eventId,
  senderId: '@alice:server',
  originServerTs: DateTime(2026),
  room: _FakeRoom(),
);

Finder _pageFinder(String eventId) => find.byWidgetPredicate(
  (widget) => widget is ImageViewer && widget.event?.eventId == eventId,
);

void main() {
  setUp(ImageDownloadQueue.resetInstance);
  tearDown(ImageDownloadQueue.resetInstance);

  group('MediaViewerView thumbnail strip', () {
    testWidgets('shows every loaded thumbnail decoded at the strip cell size', (
      tester,
    ) async {
      final landscape = await _loadableEvent(
        tester,
        'landscape',
        const Size(400, 300),
      );
      final portrait = await _loadableEvent(
        tester,
        'portrait',
        const Size(300, 400),
      );
      await _pumpStrip(tester, [landscape, portrait]);

      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(MxcImage),
          matching: find.byType(CupertinoActivityIndicator),
        ),
        findsNothing,
      );
      expect(_decodedSizeOf(tester, 'landscape'), const Size(168, 126));
      expect(_decodedSizeOf(tester, 'portrait'), const Size(126, 168));
    });

    testWidgets('decodes each thumbnail at the strip cell size', (
      tester,
    ) async {
      await _pumpStrip(tester, [
        _fileEvent('landscape', resolution: const Size(4000, 3000)),
        _fileEvent('portrait', resolution: const Size(3000, 4000)),
      ]);

      final landscape = _thumbnailOf(tester, 'landscape');
      expect(landscape.cacheWidth, isNull);
      expect(landscape.cacheHeight, 126);
      final portrait = _thumbnailOf(tester, 'portrait');
      expect(portrait.cacheWidth, 126);
      expect(portrait.cacheHeight, isNull);
    });

    testWidgets('keeps the full decode when the event has no resolution', (
      tester,
    ) async {
      await _pumpStrip(tester, [_fileEvent('unknown')]);

      final thumbnail = _thumbnailOf(tester, 'unknown');
      expect(thumbnail.cacheWidth, isNull);
      expect(thumbnail.cacheHeight, isNull);
    });
  });

  group('MediaViewerView pages', () {
    setUp(() {
      getIt.registerSingleton<DownloadMediaFileInteractor>(
        _IdleDownloadInteractor(),
      );
      getIt.registerSingleton(ResponsiveUtils());
    });
    tearDown(getIt.reset);

    testWidgets('keeps each photo with its own page when newer photos are '
        'added in front', (tester) async {
      final controller = _StripController([
        _imageEvent('photo6'),
        _imageEvent('photo5'),
      ]);
      addTearDown(controller.pageController.dispose);
      controller.showAppBarAndPreview.value = false;
      late StateSetter rebuild;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [activeMatrixClientProvider.overrideWithValue(null)],
          child: MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (_, setState) {
                  rebuild = setState;
                  return MediaViewerView(controller: controller);
                },
              ),
            ),
          ),
        ),
      );
      // Halfway to photo5, so both pages are built.
      controller.pageController.jumpTo(400);
      await tester.pump();
      final shown = tester.state(_pageFinder('photo6'));
      final next = tester.state(_pageFinder('photo5'));

      rebuild(() {
        controller.mediaEvents = [
          _imageEvent('photo7'),
          ...controller.mediaEvents,
        ];
      });
      controller.pageController.jumpTo(1200);
      await tester.pump();

      expect(tester.state(_pageFinder('photo6')), same(shown));
      expect(tester.state(_pageFinder('photo5')), same(next));
    });
  });
}
