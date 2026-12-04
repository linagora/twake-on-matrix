import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_loading_view.dart';
import 'package:twake_chat/pages/chat/chat_loading_view_style.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

const _screen = Size(390, 844);

typedef _Device = ({bool still, TextDirection direction});

const _Device _defaultDevice = (still: false, direction: TextDirection.ltr);

Future<void> _pump(
  WidgetTester tester, {
  bool isDirectChat = false,
  bool alignOwnRight = true,
  _Device device = _defaultDevice,
}) {
  tester.view.physicalSize = _screen * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        alignOwnMessagesRightProvider.overrideWithValue(alignOwnRight),
      ],
      child: MediaQuery(
        data: MediaQueryData(size: _screen, disableAnimations: device.still),
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          builder: (context, child) =>
              Directionality(textDirection: device.direction, child: child!),
          home: Scaffold(body: ChatLoadingView(isDirectChat: isDirectChat)),
        ),
      ),
    ),
  );
}

List<Rect> _rects(WidgetTester tester, bool Function(Rect) where) {
  final finder = find.byWidgetPredicate((w) => w is Bone);
  return [
    for (var i = 0; i < finder.evaluate().length; i++)
      tester.getRect(finder.at(i)),
  ].where(where).toList();
}

bool _isAvatar(Rect rect) =>
    rect.size == const Size.square(MessageStyle.avatarSize);

bool _isDate(Rect rect) => rect.height == ChatLoadingViewStyle.dateHeight;

bool _isBubble(Rect rect) => !_isAvatar(rect) && !_isDate(rect);

void main() {
  setUp(() => getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils()));
  tearDown(getIt.reset);

  group('geometry', _geometryTests);
  group('right to left', _rightToLeftTests);
  group('behaviour', _behaviourTests);
}

void _geometryTests() {
  testWidgets('draws bubbles on both sides from the bottom up, at most the '
      'bubble width', (tester) async {
    await _pump(tester);

    final bubbles = _rects(tester, _isBubble);
    final maxWidth =
        _screen.width * MessageStyle.messageBubbleMobileRatioMaxWidth;
    expect(bubbles.every((r) => r.width <= maxWidth), isTrue);
    expect(bubbles.where((r) => r.right == _screen.width - 8), isNotEmpty);
    expect(
      bubbles.where((r) => r.left > 16 && r.right < _screen.width - 8),
      isNotEmpty,
    );
    final lowest = bubbles.map((r) => r.bottom).reduce((a, b) => a > b ? a : b);
    expect(lowest, _screen.height);
    final highest = bubbles.map((r) => r.top).reduce((a, b) => a < b ? a : b);
    expect(highest, lessThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('puts a 40 avatar beside received bubbles in a group', (
    tester,
  ) async {
    await _pump(tester);

    final avatars = _rects(tester, _isAvatar);
    expect(avatars, isNotEmpty);
    expect(
      avatars.every(
        (r) =>
            r.size == const Size.square(MessageStyle.avatarSize) && r.left == 8,
      ),
      isTrue,
    );
  });

  testWidgets('keeps no avatar column in a direct chat', (tester) async {
    await _pump(tester, isDirectChat: true);

    expect(_rects(tester, _isAvatar), isEmpty);
    expect(_rects(tester, _isBubble).map((r) => r.left), contains(8));
  });

  testWidgets('keeps every bubble on the start side when own messages are '
      'not aligned right', (tester) async {
    await _pump(tester, alignOwnRight: false);

    expect(
      _rects(tester, _isBubble).every((r) => r.right < _screen.width - 8),
      isTrue,
    );
  });

  testWidgets('separates days with a centred date bone', (tester) async {
    await _pump(tester);

    final dates = _rects(tester, _isDate);
    expect(dates, isNotEmpty);
    expect(dates.first.center.dx, _screen.width / 2);
  });
}

void _rightToLeftTests() {
  testWidgets('mirrors the sides in a right-to-left locale', (tester) async {
    await _pump(tester, device: (still: false, direction: TextDirection.rtl));

    final bubbles = _rects(tester, _isBubble);
    expect(bubbles.where((r) => r.left == 8), isNotEmpty);
    expect(bubbles.every((r) => r.right <= _screen.width - 16), isTrue);
    final avatars = _rects(tester, _isAvatar);
    expect(avatars, isNotEmpty);
    expect(avatars.every((r) => r.right == _screen.width - 8), isTrue);
  });
}

void _behaviourTests() {
  testWidgets('stands still under reduce motion', (tester) async {
    await _pump(tester, device: (still: true, direction: TextDirection.ltr));

    expect(_rects(tester, _isBubble), isNotEmpty);
    expect(
      tester
          .widget<Skeletonizer>(
            find.byWidgetPredicate((w) => w is Skeletonizer),
          )
          .effect,
      isA<SolidColorEffect>(),
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('reads as loading to screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    expect(find.bySemanticsLabel('Loading...'), findsOneWidget);
    handle.dispose();
  });
}
