import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/widgets/mxc_image.dart';

import 'media_viewer_load_more_support.dart';

void main() {
  _sameEdgeTwice();
  _firstPagePreloadsNewer();
  _jumpToFirstPage();
  _newerKeepsImage();
  _littleAddedKeepsLoading();
  _prependedThumbnail();
  _noEndEndsPaging();
  _newerDoesNotRestartOlder();
  _closedWhileLoading();
  _failedOlderAsksAgain();
  _failedFirstExpansion();
  _textOnlyRun();
  _encryptedRoom();
}

void _sameEdgeTwice() {
  testWidgets(
    'asking twice for older media while a request is running sends one request',
    (tester) async {
      // 8 images already loaded so the viewer does not page on its own.
      final scenario = Scenario(
        older: olderImages(const Count(8)),
        olderEdge: olderToken,
      );
      final controller = await scenario.open(tester);
      expect(controller.mediaEvents.length, greaterThanOrEqualTo(7));

      unawaited(controller.loadMore(Direction.b));
      unawaited(controller.loadMore(Direction.b));
      await tester.pump();

      expect(scenario.client.older.requests, 1);
    },
  );
}

void _firstPagePreloadsNewer() {
  testWidgets('a gallery opened on its first page preloads newer media '
      'without any swipe', (tester) async {
    // The opened image is the newest of 8: page 0, nothing newer loaded.
    final scenario = Scenario(
      older: olderImages(const Count(7)),
      newerEdge: newerToken,
    );
    scenario.client.newer.answer = always(
      GetRoomEventsResponse(start: newerToken.value, chunk: const []),
    );

    await scenario.open(tester);

    expect(scenario.client.newer.requests, greaterThanOrEqualTo(1));
  });
}

void _jumpToFirstPage() {
  testWidgets(
    'jumping to the first page from a middle page loads newer media',
    (tester) async {
      // 5 newer, the opened image, 5 older: page 5 of 11, far from both edges.
      final scenario = Scenario(
        older: olderImages(const Count(5)),
        newer: newerImages(const Count(5)),
        olderEdge: olderToken,
        newerEdge: newerToken,
      );
      scenario.client.newer.answer = always(
        GetRoomEventsResponse(start: newerToken.value, chunk: const []),
      );

      final controller = await scenario.openWithView(tester);
      expect(controller.currentPage.value, 5);
      expect(scenario.client.newer.requests, 0);

      controller.pageController.jumpToPage(0);
      await pumpFrames(tester);

      expect(controller.currentPage.value, 0);
      expect(scenario.client.newer.requests, greaterThanOrEqualTo(1));
    },
  );
}

void _newerKeepsImage() {
  testWidgets('loading newer media keeps the image the user is looking at', (
    tester,
  ) async {
    final scenario = Scenario(
      older: olderImages(const Count(8)),
      olderEdge: olderToken,
      newerEdge: newerToken,
    );
    scenario.client.newer.answer = always(
      GetRoomEventsResponse(
        start: newerToken.value,
        end: 'newer-token-2',
        chunk: [
          image(const MediaId(r'$new1'), const MediaAt(300)),
          image(const MediaId(r'$new2'), const MediaAt(301)),
        ],
      ),
    );
    final controller = await scenario.open(tester);
    expect(controller.current, opened);

    await controller.loadMore(Direction.f);
    await tester.pump();

    expect(controller.mediaEvents.length, greaterThan(9));
    expect(controller.current, opened);
  });
}

void _littleAddedKeepsLoading() {
  testWidgets('when a load adds little, the viewer keeps loading until it is '
      '3 pages ahead of the older edge', (tester) async {
    final scenario = Scenario.nearOlderEdge();
    // Each call brings 1 image and a new token, 3 times; then no more.
    var calls = 0;
    scenario.client.older.answer = (from) {
      calls++;
      if (calls > 3) return emptyPage(from);
      return GetRoomEventsResponse(
        start: from.start,
        end: 'older-token-$calls',
        chunk: [image(MediaId('\$more$calls'), MediaAt(50 - calls))],
      );
    };

    // No manual call: opening the viewer near the older edge is enough.
    final controller = await scenario.openSettled(tester);

    expect(scenario.client.older.requests, greaterThanOrEqualTo(3));
    // 8 newer + opened + 1 older at the start, then 3 loaded.
    expect(controller.mediaEvents.length, 10 + 3);
  });
}

void _prependedThumbnail() {
  testWidgets('when newer media are prepended, the highlighted thumbnail keeps '
      'its place on screen', (tester) async {
    // 2 newer, the opened image, 8 older: the opened one is page 2.
    final scenario = Scenario(
      older: olderImages(const Count(8)),
      newer: newerImages(const Count(2)),
      newerEdge: newerToken,
    );
    final gate = scenario.client.newer.gate = Completer();
    final controller = await scenario.openWithView(tester);
    final thumbnail = find.byWidgetPredicate(
      (w) => w is MxcImage && w.event?.eventId == opened.value,
    );
    final before = tester.getRect(thumbnail).left;
    final count = controller.mediaEvents.length;

    gate.complete(
      GetRoomEventsResponse(
        start: newerToken.value,
        chunk: [
          for (var i = 0; i < 3; i++)
            image(MediaId('\$newest$i'), MediaAt(400 + i)),
        ],
      ),
    );
    await pumpFrames(tester);

    expect(controller.mediaEvents.length, count + 3);
    expect(controller.current, opened);
    expect(tester.getRect(thumbnail).left, moreOrLessEquals(before));
  });
}

void _noEndEndsPaging() {
  testWidgets('a response without end does end paging in that direction', (
    tester,
  ) async {
    final scenario = Scenario.nearOlderEdge();
    scenario.client.older.answer = (from) => GetRoomEventsResponse(
      start: from.start,
      chunk: [image(const MediaId(r'$last'), const MediaAt(50))],
    );
    final controller = await scenario.openSettled(tester);
    final before = scenario.client.older.requests;

    await controller.loadMore(Direction.b);

    expect(scenario.client.older.requests, before);
  });
}

void _newerDoesNotRestartOlder() {
  testWidgets('media added by the newer direction do not make the older '
      'direction start another round', (tester) async {
    // 3 newer, opened, 3 older: page 3 of 7 is within 3 pages of both ends.
    final scenario = Scenario(
      older: olderImages(const Count(3)),
      newer: newerImages(const Count(3)),
      olderEdge: olderToken,
      newerEdge: newerToken,
    );
    var newerCalls = 0;
    scenario.client.newer.answer = (from) {
      newerCalls++;
      return GetRoomEventsResponse(
        start: from.start,
        end: newerCalls == 1 ? 'newer-token-2' : null,
        chunk: newerCalls == 1
            ? [image(const MediaId(r'$newest'), const MediaAt(400))]
            : const [],
      );
    };
    // Older pages hold text only, with a token left every time.
    var olderCalls = 0;
    scenario.client.older.answer = (from) {
      olderCalls++;
      return GetRoomEventsResponse(
        start: from.start,
        end: 'older-token-$olderCalls',
        chunk: [text(MediaId('\$text$olderCalls'), const MediaAt(10))],
      );
    };

    await scenario.openSettled(tester);

    // One round is the first request and 10 retries.
    expect(scenario.client.older.requests, lessThanOrEqualTo(11));
  });
}

void _closedWhileLoading() {
  testWidgets('closing the viewer while older media load, then the request '
      'ending with nothing, raises no error', (tester) async {
    final scenario = Scenario.nearOlderEdge();
    await scenario.open(tester);
    expect(scenario.client.older.requests, 1);

    await tester.pumpWidget(const SizedBox());
    scenario.client.olderPage.complete(emptyPage(const PageFrom('')));
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}

void _failedOlderAsksAgain() {
  testWidgets('a failed older request does not end paging: a later trigger '
      'asks again with the same token', (tester) async {
    final scenario = Scenario.nearOlderEdge();
    final froms = <PageFrom>[];
    scenario.client.older.answer = (from) {
      froms.add(from);
      if (froms.length == 1) throw Exception('offline');
      return emptyPage(from);
    };
    final controller = await scenario.openSettled(tester);
    final before = scenario.client.older.requests;
    expect(before, greaterThanOrEqualTo(1));

    await controller.loadMore(Direction.b);

    expect(scenario.client.older.requests, greaterThan(before));
    expect(froms.last.token, olderToken.value);
  });
}

void _failedFirstExpansion() {
  testWidgets('a failed first expansion in initMediaEvents does not end '
      'paging', (tester) async {
    // Only 2 media: the opening asks for more, and that request fails.
    final scenario = Scenario(
      older: [image(const MediaId(r'$old'), const MediaAt(100))],
      olderEdge: olderToken,
    );
    final froms = <PageFrom>[];
    scenario.client.older.answer = (from) {
      froms.add(from);
      if (froms.length == 1) throw Exception('offline');
      return GetRoomEventsResponse(
        start: from.start,
        chunk: [image(const MediaId(r'$deeper'), const MediaAt(50))],
      );
    };

    final controller = await scenario.openSettled(tester);

    expect(froms.length, greaterThanOrEqualTo(2));
    expect(froms.every((f) => f.token == olderToken.value), isTrue);
    expect(controller.occurrences(const MediaId(r'$deeper')), greaterThan(0));
  });
}

void _textOnlyRun() {
  testWidgets('after a run of text-only pages with a token left, the next '
      'trigger at the edge goes on and finds the media', (tester) async {
    final scenario = Scenario.nearOlderEdge();
    const deep = MediaId(r'$deep');
    var olderCalls = 0;
    scenario.client.older.answer = (from) {
      olderCalls++;
      return GetRoomEventsResponse(
        start: from.start,
        end: 'older-token-$olderCalls',
        chunk: [
          olderCalls <= 11
              ? text(MediaId('\$text$olderCalls'), const MediaAt(10))
              : image(deep, const MediaAt(5)),
        ],
      );
    };
    final controller = await scenario.openSettled(tester);
    // The work of one trigger stays bounded.
    expect(scenario.client.older.requests, lessThanOrEqualTo(11));
    expect(controller.occurrences(deep), 0);

    // The user swipes away and back to the last page.
    controller.currentPage.value = 5;
    controller.currentPage.value = controller.mediaEvents.length - 1;
    await tester.pumpAndSettle();

    expect(controller.occurrences(deep), greaterThan(0));
    expect(scenario.client.older.requests, lessThanOrEqualTo(22));
  });
}

void _encryptedRoom() {
  testWidgets('in an encrypted room the media are still found when paging', (
    tester,
  ) async {
    final scenario = Scenario.nearOlderEdge()..encrypt();
    scenario.client.older.answer = (from) => GetRoomEventsResponse(
      start: from.start,
      chunk: [secret(const MediaId(r'$sealed'), const MediaAt(50))],
    );

    final controller = await scenario.openSettled(tester);

    expect(controller.occurrences(const MediaId(r'$sealed')), 1);
  });
}
