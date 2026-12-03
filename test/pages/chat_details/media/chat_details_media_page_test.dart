import 'dart:async';
import 'dart:typed_data';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/app_state/room/timeline_search_event_state.dart';
import 'package:twake_chat/domain/usecase/room/timeline_search_event_interactor.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/media/chat_details_media_page.dart';
import 'package:twake_chat/presentation/same_type_events_builder/same_type_events_controller.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/hero_page_route.dart';
import 'package:twake_chat/widgets/mxc_image.dart';

class _FakeSearchInteractor extends Fake
    implements TimelineSearchEventInteractor {}

class _FakeRoom extends Fake implements Room {
  @override
  String get id => '!room:server';
}

final _transparentPng = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

Event _imageEvent(String eventId, {Size? resolution}) => Event(
  content: {
    'msgtype': MessageTypes.Image,
    'body': '$eventId.jpg',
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

Future<void> _pumpGrid(WidgetTester tester, List<Event> events) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final controller = SameTypeEventsBuilderController(
    getTimeline: () async => null,
    searchFunc: (_) => true,
  );
  controller.eventsNotifier.value = Right(
    TimelineSearchEventSuccess(events: events),
  );

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: ChatDetailsMediaPage(
            controller: controller,
            handleDownloadVideoEvent: (_) async => null,
            cacheMap: {
              for (final event in events) event.eventId: _transparentPng,
            },
          ),
        ),
      ),
    ),
  );
}

MxcImage _thumbnailOf(WidgetTester tester, String eventId) =>
    tester.widget<MxcImage>(
      find.byWidgetPredicate(
        (widget) => widget is MxcImage && widget.event?.eventId == eventId,
      ),
    );

Image _decodedImageOf(WidgetTester tester, MxcImage thumbnail) =>
    tester.widget<Image>(
      find.descendant(
        of: find.byWidget(thumbnail),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              (widget.image is ResizeImage || widget.image is MemoryImage),
        ),
      ),
    );

Hero _heroOf(WidgetTester tester, MxcImage thumbnail) => tester.widget<Hero>(
  find.descendant(of: find.byWidget(thumbnail), matching: find.byType(Hero)),
);

Widget _shuttleOf(
  WidgetTester tester,
  MxcImage thumbnail,
  HeroFlightDirection direction,
) {
  final heroFinder = find.descendant(
    of: find.byWidget(thumbnail),
    matching: find.byType(Hero),
  );
  final heroContext = tester.element(heroFinder);
  return tester.widget<Hero>(heroFinder).flightShuttleBuilder!(
    heroContext,
    kAlwaysCompleteAnimation,
    direction,
    heroContext,
    heroContext,
  );
}

void main() {
  setUp(() {
    GetIt.instance
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton<TimelineSearchEventInteractor>(
        _FakeSearchInteractor(),
      );
  });

  tearDown(() => GetIt.instance.reset());

  group('ChatDetailsMediaPage image tile', () {
    testWidgets('decodes a landscape image at the tile height', (tester) async {
      await _pumpGrid(tester, [
        _imageEvent('landscape', resolution: const Size(4000, 3000)),
      ]);

      final thumbnail = _thumbnailOf(tester, 'landscape');
      expect(thumbnail.cacheWidth, isNull);
      expect(thumbnail.cacheHeight, 390);
      final image = _decodedImageOf(tester, thumbnail);
      final provider = image.image as ResizeImage;
      expect(provider.width, isNull);
      expect(provider.height, 390);
      expect(provider.policy, ResizeImagePolicy.fit);
    });

    testWidgets('decodes a portrait image at the tile width', (tester) async {
      await _pumpGrid(tester, [
        _imageEvent('portrait', resolution: const Size(3000, 4000)),
      ]);

      final thumbnail = _thumbnailOf(tester, 'portrait');
      expect(thumbnail.cacheWidth, 390);
      expect(thumbnail.cacheHeight, isNull);
    });

    testWidgets('keeps the full decode when the event has no resolution', (
      tester,
    ) async {
      await _pumpGrid(tester, [_imageEvent('unknown')]);

      final thumbnail = _thumbnailOf(tester, 'unknown');
      expect(thumbnail.cacheWidth, isNull);
      expect(thumbnail.cacheHeight, isNull);
      final image = _decodedImageOf(tester, thumbnail);
      expect(image.image, isA<MemoryImage>());
    });
  });

  group('ChatDetailsMediaPage hero flight', () {
    testWidgets('flies back to the grid with the full-size image', (
      tester,
    ) async {
      await _pumpGrid(tester, [
        _imageEvent('landscape', resolution: const Size(4000, 3000)),
      ]);

      final shuttle = _shuttleOf(
        tester,
        _thumbnailOf(tester, 'landscape'),
        HeroFlightDirection.pop,
      );

      final image = (shuttle as ClipRRect).child! as Image;
      expect(image.image, MemoryImage(_transparentPng));
    });

    testWidgets('flies the full-size image back when the viewer closes', (
      tester,
    ) async {
      await _pumpGrid(tester, [
        _imageEvent('landscape', resolution: const Size(4000, 3000)),
      ]);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          HeroPageRoute<void>(
            builder: (_) =>
                const Hero(tag: 'landscape', child: SizedBox.expand()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      navigator.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image && widget.image == MemoryImage(_transparentPng),
        ),
        findsOneWidget,
      );
    });

    testWidgets('flies to the viewer with the viewer image', (tester) async {
      await _pumpGrid(tester, [
        _imageEvent('landscape', resolution: const Size(4000, 3000)),
      ]);
      final thumbnail = _thumbnailOf(tester, 'landscape');

      final shuttle = _shuttleOf(tester, thumbnail, HeroFlightDirection.push);

      expect(shuttle, same(_heroOf(tester, thumbnail).child));
    });

    testWidgets('starts the full-size decode when the tile is tapped', (
      tester,
    ) async {
      await _pumpGrid(tester, [
        _imageEvent('landscape', resolution: const Size(4000, 3000)),
      ]);
      imageCache.clear();
      addTearDown(imageCache.clear);

      await tester.tap(find.byType(MxcImage));

      expect(imageCache.containsKey(MemoryImage(_transparentPng)), isTrue);
    });
  });
}
