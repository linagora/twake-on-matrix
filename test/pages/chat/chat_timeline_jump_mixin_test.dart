import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/data/timeline_jump/repositories/timeline_jump_repository.provider.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_candidate.dart';
import 'package:twake_chat/domain/timeline_jump/exceptions/timeline_jump_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/chat_timeline_jump_mixin.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../../domain/timeline_jump/fake_timeline_jump_repository.dart';

const _roomId = '!room:hs';

class _JumpHost extends ConsumerStatefulWidget {
  const _JumpHost({required this.loaded});

  final List<TimelineJumpCandidate> loaded;

  @override
  ConsumerState<_JumpHost> createState() => _JumpHostState();
}

class _JumpHostState extends ConsumerState<_JumpHost>
    with ChatTimelineJumpMixin {
  final List<String> revealed = [];
  Future<void>? revealAfter;
  bool revealKeepsTheTimeline = true;

  @override
  String? get roomId => _roomId;

  @override
  DateTime? get roomCreationDate => null;

  @override
  List<TimelineJumpCandidate> get timelineJumpCandidates => widget.loaded;

  @override
  Future<bool> revealTimelineJumpEvent(String eventId) async {
    revealed.add(eventId);
    await revealAfter;
    return revealKeepsTheTimeline;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextButton(onPressed: jumpToStart, child: const Text('to start')),
        TextButton(onPressed: jumpToDate, child: const Text('to date')),
      ],
    ),
  );
}

Future<void> _pumpHost(
  WidgetTester tester,
  FakeTimelineJumpRepository repository, {
  List<TimelineJumpCandidate>? loaded,
  ValueNotifier<bool>? shown,
}) async {
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [timelineJumpRepositoryProvider.overrideWithValue(repository)],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: ValueListenableBuilder<bool>(
          valueListenable: shown ?? ValueNotifier(true),
          builder: (_, isShown, _) => isShown
              ? _JumpHost(
                  loaded:
                      loaded ??
                      [
                        TimelineJumpCandidate(
                          eventId: repository.eventId,
                          originServerTs: repository.originServerTs,
                          isVisible: true,
                        ),
                      ],
                )
              : const SizedBox.shrink(),
        ),
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

List<String> _revealedIn(WidgetTester tester) => _hostIn(tester).revealed;

Future<void> _jumpToStartShows(
  WidgetTester tester,
  TimelineJumpException error,
  String message,
) async {
  await _pumpHost(tester, FakeTimelineJumpRepository(error: error));

  await tester.tap(find.text('to start'));
  await _settle(tester);

  expect(find.text(message), findsOneWidget);
  expect(_revealedIn(tester), isEmpty);
}

Future<void> _revealsTheFoundEventFromTheEpoch(WidgetTester tester) async {
  final repository = FakeTimelineJumpRepository(eventId: r'$create');
  await _pumpHost(tester, repository);

  await tester.tap(find.text('to start'));
  await _settle(tester);

  expect(_revealedIn(tester), [r'$create']);
  expect(repository.requests.single.roomId, _roomId);
  expect(repository.requests.single.from.millisecondsSinceEpoch, 0);
}

Future<void> _saysSoWhenNoEventIsFound(WidgetTester tester) =>
    _jumpToStartShows(
      tester,
      const TimelineJumpNoEventException(roomId: _roomId),
      'No message found',
    );

Future<void> _saysSoWhenNoEventFollowsThePickedDay(WidgetTester tester) async {
  await _pumpHost(
    tester,
    FakeTimelineJumpRepository(
      error: const TimelineJumpNoEventException(roomId: _roomId),
    ),
  );

  await tester.tap(find.text('to date'));
  await _settle(tester);
  await tester.tap(find.text('1'));
  await tester.tap(find.text('OK'));
  await _settle(tester);

  expect(find.text('No message on or after this date'), findsOneWidget);
  expect(_revealedIn(tester), isEmpty);
}

Future<void> _showsTheGenericErrorWhenTheRequestFails(WidgetTester tester) =>
    _jumpToStartShows(
      tester,
      TimelineJumpFailedException(roomId: _roomId, cause: Exception('offline')),
      'Oops, something went wrong…',
    );

Future<void> _showsTheGenericErrorWithoutAnAccount(WidgetTester tester) =>
    _jumpToStartShows(
      tester,
      const TimelineJumpNoClientException(),
      'Oops, something went wrong…',
    );

Future<void> _revealsTheFirstEventFromThePickedMidnight(
  WidgetTester tester,
) async {
  final repository = FakeTimelineJumpRepository(eventId: r'$morning');
  await _pumpHost(tester, repository);
  final today = DateTime.now();

  await tester.tap(find.text('to date'));
  await _settle(tester);
  await tester.tap(find.text('1'));
  await tester.tap(find.text('OK'));
  await _settle(tester);

  expect(_revealedIn(tester), [r'$morning']);
  expect(repository.requests.single.from, DateTime(today.year, today.month));
}

Future<void> _asksNothingWhenThePickerIsCancelled(WidgetTester tester) async {
  final repository = FakeTimelineJumpRepository();
  await _pumpHost(tester, repository);

  await tester.tap(find.text('to date'));
  await _settle(tester);
  await tester.tap(find.text('Cancel'));
  await _settle(tester);

  expect(repository.requests, isEmpty);
  expect(_revealedIn(tester), isEmpty);
}

Future<void> _revealsTheNextVisibleEventAfterAHiddenOne(
  WidgetTester tester,
) async {
  final sentAt = DateTime(2026, 3, 14, 9);
  final repository = FakeTimelineJumpRepository(
    eventId: r'$reaction',
    originServerTs: sentAt,
  );
  await _pumpHost(
    tester,
    repository,
    loaded: [
      TimelineJumpCandidate(
        eventId: r'$reaction',
        originServerTs: sentAt,
        isVisible: false,
      ),
      TimelineJumpCandidate(
        eventId: r'$message',
        originServerTs: sentAt.add(const Duration(seconds: 4)),
        isVisible: true,
      ),
    ],
  );

  await tester.tap(find.text('to start'));
  await _settle(tester);

  expect(_revealedIn(tester), [r'$reaction', r'$message']);
  expect(find.text('No message on or after this date'), findsNothing);
}

Future<void> _saysSoWhenNoLoadedEventIsVisible(WidgetTester tester) async {
  final repository = FakeTimelineJumpRepository(eventId: r'$reaction');
  await _pumpHost(
    tester,
    repository,
    loaded: [
      TimelineJumpCandidate(
        eventId: r'$reaction',
        originServerTs: repository.originServerTs,
        isVisible: false,
      ),
    ],
  );

  await tester.tap(find.text('to start'));
  await _settle(tester);

  expect(_revealedIn(tester), [r'$reaction']);
  expect(find.text('No message found'), findsOneWidget);
}

_JumpHostState _hostIn(WidgetTester tester) =>
    tester.state<_JumpHostState>(find.byType(_JumpHost));

Future<void> _closeTheChat(
  WidgetTester tester,
  ValueNotifier<bool> shown,
) async {
  shown.value = false;
  await tester.pump();
}

Future<void> _leavesAChatClosedDuringTheRequestAlone(
  WidgetTester tester,
) async {
  final answer = Completer<void>();
  final shown = ValueNotifier(true);
  final repository = FakeTimelineJumpRepository(answerAfter: answer.future);
  await _pumpHost(tester, repository, shown: shown);
  final host = _hostIn(tester);

  await tester.tap(find.text('to start'));
  await tester.pump();
  await _closeTheChat(tester, shown);
  answer.complete();
  await _settle(tester);

  expect(repository.requests, hasLength(1));
  expect(host.revealed, isEmpty);
  expect(tester.takeException(), isNull);
}

Future<void> _asksNothingForAChatClosedWhileThePickerIsOpen(
  WidgetTester tester,
) async {
  final shown = ValueNotifier(true);
  final repository = FakeTimelineJumpRepository();
  await _pumpHost(tester, repository, shown: shown);

  await tester.tap(find.text('to date'));
  await _settle(tester);
  await _closeTheChat(tester, shown);
  await tester.tap(find.text('1'));
  await tester.tap(find.text('OK'));
  await _settle(tester);

  expect(repository.requests, isEmpty);
  expect(tester.takeException(), isNull);
}

Future<void> _revealsNothingMoreInAChatClosedDuringTheFirstReveal(
  WidgetTester tester,
) async {
  final sentAt = DateTime(2026, 3, 14, 9);
  final shown = ValueNotifier(true);
  final repository = FakeTimelineJumpRepository(
    eventId: r'$reaction',
    originServerTs: sentAt,
  );
  await _pumpHost(
    tester,
    repository,
    shown: shown,
    loaded: [
      TimelineJumpCandidate(
        eventId: r'$reaction',
        originServerTs: sentAt,
        isVisible: false,
      ),
      TimelineJumpCandidate(
        eventId: r'$message',
        originServerTs: sentAt.add(const Duration(seconds: 4)),
        isVisible: true,
      ),
    ],
  );
  final firstReveal = Completer<void>();
  final host = _hostIn(tester)..revealAfter = firstReveal.future;

  await tester.tap(find.text('to start'));
  await _settle(tester);
  await _closeTheChat(tester, shown);
  firstReveal.complete();
  await _settle(tester);

  expect(host.revealed, [r'$reaction']);
  expect(tester.takeException(), isNull);
}

Future<void> _revealsNothingMoreWhenANewerScrollTakesOver(
  WidgetTester tester,
) async {
  final sentAt = DateTime(2026, 3, 14, 9);
  final repository = FakeTimelineJumpRepository(
    eventId: r'$reaction',
    originServerTs: sentAt,
  );
  await _pumpHost(
    tester,
    repository,
    loaded: [
      TimelineJumpCandidate(
        eventId: r'$reaction',
        originServerTs: sentAt,
        isVisible: false,
      ),
      TimelineJumpCandidate(
        eventId: r'$message',
        originServerTs: sentAt.add(const Duration(seconds: 4)),
        isVisible: true,
      ),
    ],
  );
  final host = _hostIn(tester)..revealKeepsTheTimeline = false;

  await tester.tap(find.text('to start'));
  await _settle(tester);

  expect(host.revealed, [r'$reaction']);
  expect(find.text('No message on or after this date'), findsNothing);
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));

  tearDown(() => GetIt.instance.reset());

  testWidgets(
    'jumpToStart_whenAnEventIsFound_revealsItFromTheEpoch',
    _revealsTheFoundEventFromTheEpoch,
  );
  testWidgets(
    'jumpToStart_whenNoEventIsFound_saysSoAndStays',
    _saysSoWhenNoEventIsFound,
  );
  testWidgets(
    'jumpToStart_whenTheRequestFails_showsTheGenericError',
    _showsTheGenericErrorWhenTheRequestFails,
  );
  testWidgets(
    'jumpToStart_withoutASignedInAccount_showsTheGenericError',
    _showsTheGenericErrorWithoutAnAccount,
  );
  testWidgets(
    'jumpToDate_onAPickedDay_revealsTheFirstEventFromItsMidnight',
    _revealsTheFirstEventFromThePickedMidnight,
  );
  testWidgets(
    'jumpToDate_whenNoEventIsFound_saysNoMessageOnOrAfterTheDay',
    _saysSoWhenNoEventFollowsThePickedDay,
  );
  testWidgets(
    'jumpToDate_whenThePickerIsCancelled_asksNothing',
    _asksNothingWhenThePickerIsCancelled,
  );
  testWidgets(
    'jumpToStart_onAHiddenEvent_revealsTheNextVisibleOne',
    _revealsTheNextVisibleEventAfterAHiddenOne,
  );
  testWidgets(
    'jumpToStart_whenNoLoadedEventIsVisible_saysSo',
    _saysSoWhenNoLoadedEventIsVisible,
  );
  testWidgets(
    'jumpToStart_whenTheChatClosesDuringTheRequest_revealsNothing',
    _leavesAChatClosedDuringTheRequestAlone,
  );
  testWidgets(
    'jumpToDate_whenTheChatClosesWhileThePickerIsOpen_asksNothing',
    _asksNothingForAChatClosedWhileThePickerIsOpen,
  );
  testWidgets(
    'jumpToStart_whenTheChatClosesDuringTheFirstReveal_revealsNothingMore',
    _revealsNothingMoreInAChatClosedDuringTheFirstReveal,
  );
  testWidgets(
    'jumpToStart_whenANewerScrollTakesOverDuringTheFirstReveal_revealsNothingMore',
    _revealsNothingMoreWhenANewerScrollTakesOver,
  );
}
