import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/chat_scroll_bottom_pin.dart';

const _frame = Duration(milliseconds: 16);

class _GrowingList {
  _GrowingList() {
    pin = ChatScrollBottomPin(
      scrollController: scrollController,
      onPinStart: () => starts++,
      onPinEnd: () => ends++,
    );
  }

  final scrollController = ScrollController();
  final itemCount = ValueNotifier<int>(30);
  final lastRowHeight = ValueNotifier<double>(100);
  late final ChatScrollBottomPin pin;
  int starts = 0;
  int ends = 0;

  ScrollPosition get position => scrollController.position;

  bool get isAtBottom => position.pixels == position.maxScrollExtent;

  Future<void> pump(WidgetTester tester) async {
    addTearDown(() {
      pin.dispose();
      scrollController.dispose();
      itemCount.dispose();
      lastRowHeight.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationListener<ScrollStartNotification>(
          onNotification: (_) {
            pin.onScrollStart();
            return false;
          },
          child: ListenableBuilder(
            listenable: Listenable.merge([itemCount, lastRowHeight]),
            builder: (context, _) => ListView.builder(
              controller: scrollController,
              itemCount: itemCount.value,
              itemBuilder: (context, index) => SizedBox(
                height: index == itemCount.value - 1
                    ? lastRowHeight.value
                    : 100,
                child: Text('row $index'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Future<_GrowingList> started(WidgetTester tester) async {
    final list = _GrowingList();
    await list.pump(tester);
    list.pin.start();
    return list;
  }

  Future<void> pumpFrames(WidgetTester tester, int frames) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(_frame);
    }
  }

  Future<void> growOverFrames(WidgetTester tester, int frames) async {
    for (var i = 0; i < frames; i++) {
      itemCount.value += 2;
      await tester.pump(_frame);
    }
  }
}

void main() {
  group('ChatScrollBottomPin', () {
    testWidgets(
      'ends pinned at the bottom of a list that grows over frames',
      _endsPinnedAtBottom,
    );
    testWidgets(
      'follows the last row when it grows after the list is stable',
      _followsLateRowGrowth,
    );
    testWidgets(
      'a user drag cancels pinning with no yank back',
      _userDragCancels,
    );
    testWidgets(
      'the scroll start of its own jumpTo does not cancel it',
      _ownJumpKeepsPin,
    );
    testWidgets(
      'gives up after the time cap while the list keeps growing',
      _stopsAtTimeCap,
    );
    testWidgets(
      'a restart ends the previous pin before starting again',
      _restartEndsPrevious,
    );
    testWidgets(
      'does nothing when the list has no scroll position',
      _noPositionDoesNothing,
    );
    testWidgets(
      'stops when the list is removed while it pins',
      _stopsWhenListRemoved,
    );
    testWidgets(
      'dispose while it pins leaves no ticker and calls no end',
      _disposeWhilePinning,
    );
  });
}

Future<void> _endsPinnedAtBottom(WidgetTester tester) async {
  final list = await _GrowingList.started(tester);
  await list.growOverFrames(tester, 5);
  await tester.pump(_frame);

  expect(list.isAtBottom, isTrue);
  expect(list.position.maxScrollExtent, greaterThan(0));
}

Future<void> _followsLateRowGrowth(WidgetTester tester) async {
  final list = await _GrowingList.started(tester);
  await list.pumpFrames(tester, 15);
  expect(list.isAtBottom, isTrue);

  list.lastRowHeight.value = 400;
  await list.pumpFrames(tester, 2);

  expect(list.pin.isActive, isTrue);
  expect(list.isAtBottom, isTrue);
}

Future<void> _userDragCancels(WidgetTester tester) async {
  final list = await _GrowingList.started(tester);
  await list.growOverFrames(tester, 2);
  await tester.pump(_frame);
  expect(list.isAtBottom, isTrue);

  final gesture = await tester.startGesture(
    tester.getCenter(find.byType(ListView)),
  );
  await gesture.moveBy(const Offset(0, 40));
  await gesture.moveBy(const Offset(0, 300));
  await tester.pump(_frame);
  final draggedTo = list.position.pixels;

  expect(list.pin.isActive, isFalse);
  expect(draggedTo, lessThan(list.position.maxScrollExtent));

  await list.growOverFrames(tester, 5);

  expect(list.position.pixels, draggedTo);
  await gesture.up();
  await tester.pumpAndSettle();
  expect(list.ends, list.starts);
}

Future<void> _ownJumpKeepsPin(WidgetTester tester) async {
  final list = await _GrowingList.started(tester);
  await list.growOverFrames(tester, 1);
  await tester.pump(_frame);

  expect(list.pin.isActive, isTrue);
  expect(list.isAtBottom, isTrue);
}

Future<void> _stopsAtTimeCap(WidgetTester tester) async {
  final list = await _GrowingList.started(tester);
  final frames =
      ChatScrollBottomPin.maxDuration.inMilliseconds ~/ _frame.inMilliseconds +
      2;
  await list.growOverFrames(tester, frames);

  expect(list.pin.isActive, isFalse);
  expect(list.ends, 1);
  expect(tester.binding.transientCallbackCount, 0);
}

Future<void> _restartEndsPrevious(WidgetTester tester) async {
  final list = await _GrowingList.started(tester);
  await list.growOverFrames(tester, 1);
  list.pin.start();

  expect(list.starts, 2);
  expect(list.ends, 1);
  expect(list.pin.isActive, isTrue);

  list.pin.stop();
  expect(list.ends, 2);
  expect(tester.binding.transientCallbackCount, 0);
}

Future<void> _noPositionDoesNothing(WidgetTester tester) async {
  final scrollController = ScrollController();
  final pin = ChatScrollBottomPin(
    scrollController: scrollController,
    onPinStart: () => fail('must not start'),
    onPinEnd: () => fail('must not end'),
  );
  addTearDown(() {
    pin.dispose();
    scrollController.dispose();
  });

  pin.start();

  expect(pin.isActive, isFalse);
}

Future<void> _stopsWhenListRemoved(WidgetTester tester) async {
  final list = await _GrowingList.started(tester);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(_frame);

  expect(list.pin.isActive, isFalse);
  expect(list.ends, 1);
  expect(tester.binding.transientCallbackCount, 0);
}

Future<void> _disposeWhilePinning(WidgetTester tester) async {
  final list = await _GrowingList.started(tester);
  list.pin.dispose();
  await list.growOverFrames(tester, 2);

  expect(list.pin.isActive, isFalse);
  expect(list.ends, 0);
  expect(tester.binding.transientCallbackCount, 0);
}
