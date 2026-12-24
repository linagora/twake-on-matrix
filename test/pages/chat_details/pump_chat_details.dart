import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/room_notifications/repositories/mobile_notifications_repository_impl.provider.dart';
import 'package:twake_chat/domain/saved_messages_room/usecases/watch_saved_messages_room_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details_app_bar.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/chat_details_page_enum.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view_style.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/notes_room_extension.dart';

import 'chat_details_app_bar_test.mocks.dart';
import 'room_mobile_notifications/fake_mobile_notifications_repository.dart';

const groupName = 'Group';
const itemCount = 100;
const itemHeight = 60.0;

enum GroupKind { group, space, notes }

class FakeGroup {
  const FakeGroup({
    this.name = groupName,
    this.joinedMembers = 0,
    this.topic = '',
    this.kind = GroupKind.group,
  });

  final String name;
  final int joinedMembers;
  final String topic;
  final GroupKind kind;
}

class DetailsScreen {
  const DetailsScreen({
    this.tabs = const [ChatDetailsPage.members],
    this.memberCount = itemCount,
    this.onAction,
    this.theme,
  });

  final List<ChatDetailsPage> tabs;
  final int memberCount;
  final VoidCallback? onAction;
  final ThemeData? theme;
}

typedef DetailsStores = ({
  String? savedMessagesRoomId,
  FakeMobileNotificationsRepository? mobileNotifications,
});

MockRoom _group(FakeGroup group) {
  final room = MockRoom();
  if (group.kind == GroupKind.notes) {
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
  when(room.isSpace).thenReturn(group.kind == GroupKind.space);
  when(room.id).thenReturn('!group:example.org');
  when(room.client).thenReturn(MockClient());
  when(room.summary).thenReturn(
    RoomSummary.fromJson({'m.joined_member_count': group.joinedMembers}),
  );
  when(room.getLocalizedDisplayname(any)).thenReturn(group.name);
  when(room.topic).thenReturn(group.topic);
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
              SizedBox(height: itemHeight, child: Text('member $index')),
        ),
      ],
    ),
  );
}

Future<void> pumpDetails(
  WidgetTester tester, {
  FakeGroup group = const FakeGroup(),
  DetailsScreen screen = const DetailsScreen(),
  DetailsStores? stores,
}) async {
  final muteNotifier = ValueNotifier(PushRuleState.notify);
  addTearDown(muteNotifier.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mobileNotificationsRepositoryProvider.overrideWithValue(
          stores?.mobileNotifications ?? FakeMobileNotificationsRepository(),
        ),
        savedMessagesRoomIdProvider.overrideWith(
          (ref) => Stream.value(stores?.savedMessagesRoomId),
        ),
      ],
      child: MaterialApp(
        theme: screen.theme,
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: DefaultTabController(
            length: screen.tabs.length,
            child: NestedScrollView(
              physics: const ClampingScrollPhysics(),
              headerSliverBuilder: (_, innerBoxIsScrolled) => [
                ChatDetailsAppBar(
                  room: _group(group),
                  onToggleNotification: () {},
                  muteNotifier: muteNotifier,
                  tabList: screen.tabs,
                  onMessage: screen.onAction,
                  onSearch: screen.onAction,
                  onShare: screen.onAction,
                  tabController: null,
                  innerBoxIsScrolled: innerBoxIsScrolled,
                ),
              ],
              body: _members(screen.memberCount),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
