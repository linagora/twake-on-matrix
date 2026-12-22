import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/room_notifications/repositories/mobile_notifications_repository_impl.provider.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/watch_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details_app_bar.dart';
import 'package:twake_chat/pages/chat_details/chat_details_group_description_view.dart';
import 'package:twake_chat/pages/chat_details/chat_details_header_stack.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/chat_details_page_enum.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view_style.dart';
import 'package:twake_chat/pages/chat_details/room_mobile_notifications/room_mobile_notifications_switch.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/notes_room_extension.dart';

import 'chat_details_app_bar_test.mocks.dart';
import 'room_mobile_notifications/fake_mobile_notifications_repository.dart';

const _groupName = 'Group';
const _itemCount = 100;
const _itemHeight = 60.0;

MockRoom _group({
  String topic = '',
  bool isSpace = false,
  bool isNotesRoom = false,
}) {
  final room = MockRoom();
  if (isNotesRoom) {
    when(room.getState(EventTypes.RoomCreate)).thenReturn(
      Event(
        content: {'type': NotesRoomExtension.type},
        type: EventTypes.RoomCreate,
        eventId: '\$create',
        senderId: '@me:example.org',
        originServerTs: DateTime(2026),
        stateKey: '',
        room: room,
      ),
    );
  }
  when(room.isSpace).thenReturn(isSpace);
  when(room.id).thenReturn('!group:example.org');
  when(room.client).thenReturn(MockClient());
  when(room.summary).thenReturn(RoomSummary.fromJson({}));
  when(room.getLocalizedDisplayname(any)).thenReturn(_groupName);
  when(room.topic).thenReturn(topic);
  return room;
}

Widget _members(int count) {
  return Padding(
    padding: ChatDetailViewStyle.paddingTabBarView,
    child: CustomScrollView(
      slivers: [
        SliverList.builder(
          itemCount: count,
          itemBuilder: (_, index) =>
              SizedBox(height: _itemHeight, child: Text('member $index')),
        ),
      ],
    ),
  );
}

Future<void> _pumpDetails(
  WidgetTester tester, {
  int memberCount = _itemCount,
  String topic = '',
  bool isSpace = false,
  bool isNotesRoom = false,
  String? savedMessagesRoomId,
  FakeMobileNotificationsRepository? mobileNotifications,
}) async {
  final muteNotifier = ValueNotifier(PushRuleState.notify);
  addTearDown(muteNotifier.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mobileNotificationsRepositoryProvider.overrideWithValue(
          mobileNotifications ?? FakeMobileNotificationsRepository(),
        ),
        savedMessagesRoomIdProvider.overrideWith(
          (ref) => Stream.value(savedMessagesRoomId),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: DefaultTabController(
            length: 1,
            child: NestedScrollView(
              physics: const ClampingScrollPhysics(),
              headerSliverBuilder: (_, innerBoxIsScrolled) => [
                ChatDetailsAppBar(
                  room: _group(
                    topic: topic,
                    isSpace: isSpace,
                    isNotesRoom: isNotesRoom,
                  ),
                  onToggleNotification: () {},
                  muteNotifier: muteNotifier,
                  tabList: const [ChatDetailsPage.members],
                  tabController: null,
                  innerBoxIsScrolled: innerBoxIsScrolled,
                ),
              ],
              body: _members(memberCount),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _scrollMembers(WidgetTester tester, double dy) async {
  await tester.dragFrom(const Offset(400, 550), Offset(0, dy));
  await tester.pumpAndSettle();
}

@GenerateNiceMocks([MockSpec<Room>(), MockSpec<Client>()])
void main() {
  group('ChatDetailsAppBar', () {
    _layoutTests();
    _mobileNotificationsTests();
    _collapseTests();
    _scrollTests();
  });
}

void _useNarrowPhoneAtScaleThree(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = 3;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void _layoutTests() {
  testWidgets('the first member starts right below the tabs', (tester) async {
    await _pumpDetails(tester);

    expect(
      tester.getRect(find.text('member 0')).top,
      closeTo(tester.getRect(find.byType(TabBar)).bottom, 1),
    );
  });

  testWidgets('the group header spans the full width', (tester) async {
    await _pumpDetails(tester);

    expect(
      tester.getRect(find.byType(ChatDetailsHeaderStack)).width,
      tester.getRect(find.byType(Scaffold)).width,
    );
  });

  testWidgets('a very large text size does not overflow the group header', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _pumpDetails(tester);

    expect(tester.takeException(), isNull);
  });

  testWidgets('a text scale of 3 does not overflow the group header on a '
      '360 dp phone', (tester) async {
    _useNarrowPhoneAtScaleThree(tester);

    await _pumpDetails(tester);

    expect(tester.takeException(), isNull);
  });

  testWidgets('on a 360 dp phone at text scale 3, expanding the group header '
      'never makes it smaller', (tester) async {
    _useNarrowPhoneAtScaleThree(tester);
    await _pumpDetails(tester);
    tester.takeException();
    final collapsedTabs = tester.getRect(find.byType(TabBar)).top;

    await tester.tapAt(const Offset(100, 100));
    await tester.pumpAndSettle();
    tester.takeException();

    expect(
      tester.getRect(find.byType(TabBar)).top,
      greaterThanOrEqualTo(collapsedTabs),
    );
  });

  testWidgets('a long description pushes the tabs below it', (tester) async {
    await _pumpDetails(tester);
    final shortTabs = tester.getRect(find.byType(TabBar));

    await _pumpDetails(tester, topic: List.filled(40, 'word').join(' '));

    final longTabs = tester.getRect(find.byType(TabBar));
    expect(longTabs.top, greaterThan(shortTabs.top));
    expect(
      tester.getRect(find.byType(ChatDetailsGroupDescriptionView)).bottom,
      lessThanOrEqualTo(longTabs.top),
    );
    expect(
      tester.getRect(find.text('member 0')).top,
      greaterThanOrEqualTo(longTabs.bottom),
    );
  });

  testWidgets('tapping the group info expands the header above the tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pumpDetails(tester);
    final tabsBefore = tester.getRect(find.byType(TabBar));

    await tester.tapAt(const Offset(100, 100));
    await tester.pumpAndSettle();

    final tabsAfter = tester.getRect(find.byType(TabBar));
    expect(tabsAfter.top, greaterThan(tabsBefore.top));
    expect(
      tester.getRect(find.text('member 0')).top,
      greaterThanOrEqualTo(tabsAfter.bottom),
    );
  });
}

void _mobileNotificationsTests() {
  testWidgets('the mobile notifications switch sits above the tabs', (
    tester,
  ) async {
    await _pumpDetails(tester, topic: 'topic');

    final switchRect = tester.getRect(
      find.byType(RoomMobileNotificationsSwitch),
    );
    expect(
      tester.getRect(find.byType(ChatDetailsGroupDescriptionView)).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(TabBar)).top),
    );
    expect(
      switchRect.bottom,
      lessThanOrEqualTo(tester.getRect(find.text('topic')).top),
    );
  });

  testWidgets('the switch can be tapped inside the header', (tester) async {
    final repository = FakeMobileNotificationsRepository();
    await _pumpDetails(tester, mobileNotifications: repository);

    await tester.tap(find.byType(RoomMobileNotificationsSwitch));
    await tester.pumpAndSettle();

    expect(repository.saves, [
      (roomId: '!group:example.org', isEnabled: false),
    ]);
  });

  testWidgets('a space has no mobile notifications switch', (tester) async {
    await _pumpDetails(tester, isSpace: true);

    expect(find.byType(RoomMobileNotificationsSwitch), findsNothing);
  });
}

void _collapseTests() {
  testWidgets('scrolling the members collapses the header to the tabs', (
    tester,
  ) async {
    await _pumpDetails(tester);
    final bodyTop = tester.getRect(find.byType(Scaffold)).top;

    await _scrollMembers(tester, -2000);

    expect(tester.getRect(find.byType(TabBar)).top, bodyTop);
    expect(find.text(_groupName).hitTestable(), findsNothing);
  });

  testWidgets('the members list starts below the collapsed tabs', (
    tester,
  ) async {
    await _pumpDetails(tester);
    final bodyTop = tester.getRect(find.byType(Scaffold)).top;
    final collapseDistance = tester.getRect(find.byType(TabBar)).top - bodyTop;

    await _scrollMembers(tester, -collapseDistance);

    expect(tester.getRect(find.byType(TabBar)).top, bodyTop);
    expect(
      tester.getRect(find.text('member 0')).top,
      closeTo(tester.getRect(find.byType(TabBar)).bottom, 1),
    );
  });

  testWidgets('a short members list stays below the collapsed tabs', (
    tester,
  ) async {
    await _pumpDetails(tester, memberCount: 3);

    await _scrollMembers(tester, -2000);

    expect(
      tester.getRect(find.text('member 0')).top,
      greaterThanOrEqualTo(tester.getRect(find.byType(TabBar)).bottom),
    );
  });

  testWidgets(
    'on a 375x667 phone the collapsed header leaves the list all but the tabs',
    (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pumpDetails(tester);
      final body = tester.getRect(find.byType(Scaffold));

      await tester.dragFrom(const Offset(187, 600), const Offset(0, -2000));
      await tester.pumpAndSettle();

      final tabs = tester.getRect(find.byType(TabBar));
      expect(tabs.top, body.top);
      expect(body.bottom - tabs.bottom, body.height - tabs.height);
      expect(body.bottom - tabs.bottom, greaterThan(600));
    },
  );
}

void _scrollTests() {
  testWidgets('the last member can be scrolled fully into view', (
    tester,
  ) async {
    await _pumpDetails(tester);
    final screenBottom = tester.getRect(find.byType(Scaffold)).bottom;

    await _scrollMembers(tester, -_itemCount * _itemHeight * 2);

    expect(
      tester.getRect(find.text('member ${_itemCount - 1}')).bottom,
      lessThanOrEqualTo(screenBottom),
    );
  });

  testWidgets('the group header scrolls with the list, at the same speed', (
    tester,
  ) async {
    await _pumpDetails(tester);
    final nameBefore = tester.getRect(find.text(_groupName)).top;
    final tabsBefore = tester.getRect(find.byType(TabBar)).top;

    await _scrollMembers(tester, -100);

    expect(tester.getRect(find.byType(TabBar)).top, tabsBefore - 100);
    expect(tester.getRect(find.text(_groupName)).top, nameBefore - 100);
  });

  testWidgets('scrolling back to the top shows the group header again', (
    tester,
  ) async {
    await _pumpDetails(tester);
    final nameBefore = tester.getRect(find.text(_groupName));

    await _scrollMembers(tester, -2000);
    await _scrollMembers(tester, 4000);

    expect(tester.getRect(find.text(_groupName)), nameBefore);
    expect(find.text('member 0'), findsOneWidget);
  });

  testWidgets('the Saved messages room is titled Saved messages', (
    tester,
  ) async {
    await _pumpDetails(
      tester,
      isNotesRoom: true,
      savedMessagesRoomId: '!group:example.org',
    );

    expect(find.text('Saved messages'), findsOneWidget);
    expect(find.text(_groupName), findsNothing);
  });

  testWidgets('a stored room of another type keeps its name', (tester) async {
    await _pumpDetails(tester, savedMessagesRoomId: '!group:example.org');

    expect(find.text(_groupName), findsOneWidget);
    expect(find.text('Saved messages'), findsNothing);
  });
}
