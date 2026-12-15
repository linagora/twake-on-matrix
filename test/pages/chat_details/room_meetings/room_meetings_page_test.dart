import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/meeting/datasources_impl/room_meetings_datasource_impl.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/exceptions/room_meetings_exception.dart';
import 'package:twake_chat/domain/meeting/repositories/room_meetings_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/room_meetings/room_meetings_page.dart';
import 'package:twake_chat/pages/meeting/widgets/meeting_content.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

const _roomId = '!team:example.org';

class _FakeRepository implements RoomMeetingsRepository {
  _FakeRepository(this.meetings);

  final Stream<List<RoomMeeting>> meetings;

  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) => meetings;
}

RoomMeeting _meeting(String title, {Uri? calendarUrl}) => RoomMeeting(
  id: title,
  meeting: Meeting(
    title: title,
    start: DateTime.utc(2099, 1, 5, 9),
    end: DateTime.utc(2099, 1, 5, 10),
    isAllDay: false,
    calendarUrl: calendarUrl,
  ),
);

Future<void> _pump(WidgetTester tester, List<RoomMeeting> meetings) =>
    _pumpWatching(tester, Stream.value(meetings));

Future<void> _pumpWatching(
  WidgetTester tester,
  Stream<List<RoomMeeting>> meetings,
) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        roomMeetingsRepositoryProvider.overrideWithValue(
          _FakeRepository(meetings),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: const Scaffold(body: RoomMeetingsPage(roomId: _roomId)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  testWidgets('shows a meeting with its link to the calendar', (tester) async {
    await _pump(tester, [
      _meeting('Roadmap', calendarUrl: Uri.parse('https://cal.example.org/e')),
    ]);

    expect(find.text('Roadmap'), findsOneWidget);
    expect(find.text('See in your Calendar'), findsOneWidget);
    expect(find.text('See all'), findsNothing);
  });

  testWidgets('shows three meetings and See all for the rest', (tester) async {
    await _pump(tester, [
      for (final title in ['Alpha', 'Bravo', 'Charlie', 'Delta'])
        _meeting(title),
    ]);

    expect(find.text('Charlie'), findsOneWidget);
    expect(find.text('Delta'), findsNothing);

    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();

    expect(find.text('Delta'), findsOneWidget);
    expect(find.text('See all'), findsNothing);
  });

  testWidgets('shows Details unavailable for a meeting without details', (
    tester,
  ) async {
    await _pump(tester, [_meeting('Roadmap'), const RoomMeeting(id: 'gone')]);

    expect(find.text('Roadmap'), findsOneWidget);
    expect(find.text('Details unavailable'), findsOneWidget);
    expect(find.byType(UnavailableMeetingContent), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
  });

  group('shows no meeting', () {
    final watched = <String, Stream<List<RoomMeeting>> Function()>{
      'while the meetings load': () =>
          StreamController<List<RoomMeeting>>().stream,
      'when the room has none': () => Stream.value(const []),
      'when the meetings cannot be read': () =>
          Stream.error(RoomMeetingsReadException(Exception('unreadable'))),
    };
    for (final MapEntry(key: name, value: meetings) in watched.entries) {
      testWidgets(name, (tester) async {
        await _pumpWatching(tester, meetings());

        expect(find.byType(MeetingContent), findsNothing);
        expect(find.byType(UnavailableMeetingContent), findsNothing);
        expect(find.text('See all'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('keeps the meetings shown when a later read fails', (
    tester,
  ) async {
    final meetings = StreamController<List<RoomMeeting>>();
    addTearDown(meetings.close);
    await _pumpWatching(tester, meetings.stream);

    meetings
      ..add([_meeting('Roadmap')])
      ..addError(RoomMeetingsReadException(Exception('unreadable')));
    await tester.pumpAndSettle();

    expect(find.text('Roadmap'), findsOneWidget);
  });
}
