import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/widgets/mxc_image.dart';

class _FakeRoom extends Fake implements Room {
  @override
  String get id => '!room:server';
}

final _imageBytes = Uint8List.fromList(List<int>.generate(64, (i) => i));

Event _imageEvent({String? mimetype}) => Event(
  content: {
    'msgtype': MessageTypes.Image,
    'body': 'photo.jpg',
    'url': 'mxc://server/photo',
    'info': {'w': 4000, 'h': 3000, 'mimetype': ?mimetype},
  },
  type: EventTypes.Message,
  eventId: r'$photo',
  senderId: '@alice:server',
  originServerTs: DateTime(2026),
  room: _FakeRoom(),
);

MxcImage _thumbnail(
  Event event, {
  int? cacheHeight,
  bool rounded = false,
  bool heroFlightAtFullSize = true,
}) => MxcImage(
  event: event,
  width: 130,
  height: 130,
  fit: BoxFit.cover,
  isPreview: true,
  onTapPreview: () {},
  cacheKey: event.eventId,
  cacheMap: {event.eventId: _imageBytes},
  cacheHeight: cacheHeight,
  rounded: rounded,
  heroFlightAtFullSize: heroFlightAtFullSize,
);

Future<void> _pump(
  WidgetTester tester,
  MxcImage thumbnail, {
  ValueNotifier<Widget>? shuttleSlot,
}) async {
  imageCache.clear();
  addTearDown(imageCache.clear);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [activeMatrixClientProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SizedBox.square(dimension: 130, child: thumbnail),
              if (shuttleSlot != null)
                SizedBox.square(
                  dimension: 130,
                  child: ValueListenableBuilder<Widget>(
                    valueListenable: shuttleSlot,
                    builder: (_, shuttle, _) => shuttle,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

Finder get _hero =>
    find.descendant(of: find.byType(MxcImage), matching: find.byType(Hero));

Iterable<ImageProvider> _imagesInShuttleSlot(WidgetTester tester) => tester
    .widgetList<Image>(
      find.descendant(
        of: find.byType(ValueListenableBuilder<Widget>),
        matching: find.byType(Image),
      ),
    )
    .map((image) => image.image);

Widget _popShuttle(WidgetTester tester) {
  final heroContext = tester.element(_hero);
  return tester.widget<Hero>(_hero).flightShuttleBuilder!(
    heroContext,
    kAlwaysCompleteAnimation,
    HeroFlightDirection.pop,
    heroContext,
    heroContext,
  );
}

bool get _fullSizeDecodeStarted =>
    imageCache.containsKey(MemoryImage(_imageBytes));

void main() {
  group('MxcImage hero flight', () {
    _keepsTheTileFlight();
    _fliesBackAtFullSize();
  });
}

void _keepsTheTileFlight() {
  testWidgets('keeps the default flight without a cache size', (tester) async {
    await _pump(tester, _thumbnail(_imageEvent()));

    await tester.tap(find.byType(MxcImage));

    expect(tester.widget<Hero>(_hero).flightShuttleBuilder, isNull);
    expect(_fullSizeDecodeStarted, isFalse);
  });

  testWidgets('keeps the default flight for a resized image not asking for '
      'a full-size flight', (tester) async {
    await _pump(
      tester,
      _thumbnail(_imageEvent(), cacheHeight: 390, heroFlightAtFullSize: false),
    );

    await tester.tap(find.byType(MxcImage));

    expect(tester.widget<Hero>(_hero).flightShuttleBuilder, isNull);
    expect(_fullSizeDecodeStarted, isFalse);
  });

  testWidgets('flies back with the tile image for an AVIF image', (
    tester,
  ) async {
    await _pump(
      tester,
      _thumbnail(_imageEvent(mimetype: 'image/avif'), cacheHeight: 390),
    );

    await tester.tap(find.byType(MxcImage));

    expect(_popShuttle(tester), same(tester.widget<Hero>(_hero).child));
    expect(_fullSizeDecodeStarted, isFalse);
  });
}

void _fliesBackAtFullSize() {
  testWidgets('keeps the rounded corners on the flight back', (tester) async {
    await _pump(
      tester,
      _thumbnail(_imageEvent(), cacheHeight: 390, rounded: true),
    );

    final shuttle = _popShuttle(tester) as ClipRRect;

    expect(shuttle.borderRadius, BorderRadius.circular(12.0));
  });

  testWidgets('shows the tile decode until the full-size image is ready', (
    tester,
  ) async {
    final shuttleSlot = ValueNotifier<Widget>(const SizedBox());
    addTearDown(shuttleSlot.dispose);
    await _pump(
      tester,
      _thumbnail(_imageEvent(), cacheHeight: 390),
      shuttleSlot: shuttleSlot,
    );

    shuttleSlot.value = _popShuttle(tester);
    await tester.pump();

    expect(_imagesInShuttleSlot(tester), contains(isA<ResizeImage>()));
  });

  testWidgets('flies back with the tile placeholder before the image loads', (
    tester,
  ) async {
    final event = _imageEvent();
    await _pump(
      tester,
      MxcImage(
        event: event,
        cacheKey: event.eventId,
        cacheMap: const {},
        cacheHeight: 390,
        heroFlightAtFullSize: true,
      ),
    );

    expect(_popShuttle(tester), same(tester.widget<Hero>(_hero).child));
  });

  testWidgets('falls back to the tile when the full-size decode fails', (
    tester,
  ) async {
    final shuttleSlot = ValueNotifier<Widget>(const SizedBox());
    addTearDown(shuttleSlot.dispose);
    await _pump(
      tester,
      _thumbnail(_imageEvent(), cacheHeight: 390),
      shuttleSlot: shuttleSlot,
    );

    shuttleSlot.value = _popShuttle(tester);
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(_imagesInShuttleSlot(tester), contains(isA<ResizeImage>()));
  });
}
