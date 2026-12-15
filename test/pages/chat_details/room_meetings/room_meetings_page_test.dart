import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/data/meeting/datasources_impl/room_meetings_datasource_impl.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/meeting/entities/meeting.dart';
import 'package:twake_chat/domain/meeting/entities/room_meeting.dart';
import 'package:twake_chat/domain/meeting/repositories/room_meetings_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/room_meetings/room_meetings_page.dart';
import 'package:twake_chat/pages/meeting/widgets/meeting_content.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

const _roomId = '!team:example.org';

class _FakeRepository implements RoomMeetingsRepository {
  _FakeRepository(this.meetings);

  final List<RoomMeeting> meetings;

  @override
  Stream<List<RoomMeeting>> watchRoomMeetings(String roomId) =>
      Stream.value(meetings);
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

Future<void> _pump(WidgetTester tester, List<RoomMeeting> meetings) async {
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
}
