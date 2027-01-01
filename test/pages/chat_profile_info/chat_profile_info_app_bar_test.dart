import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart'
    show MatrixDefaultLocalizations, MatrixLocalizations, Room, User;
import 'package:mockito/mockito.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/data/room_notifications/repositories/mobile_notifications_repository_impl.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/group_info/entities/room_encryption.dart';
import 'package:twake_chat/domain/model/user_info/user_info.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/chat_details_page_enum.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view_style.dart';
import 'package:twake_chat/pages/chat_details/room_mobile_notifications/room_mobile_notifications_switch.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_app_bar.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_app_bar_view.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_details.dart';
import 'package:twake_chat/pages/chat_profile_info/encryption/direct_chat_encryption_controller.dart';
import 'package:twake_chat/pages/chat_profile_info/encryption/direct_chat_encryption_switch.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/pages/shared_chats/providers/shared_chats_provider.dart';
import 'package:twake_chat/pages/shared_chats/widgets/shared_chats_section.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/avatar/secondary_avatar.dart';

import '../../utils/app_font.dart';
import '../../utils/avatar_initials.dart';
import '../chat_details/chat_details_app_bar_test.mocks.dart';
import '../chat_details/room_mobile_notifications/fake_mobile_notifications_repository.dart';
import '../shared_chats/shared_chat_fixture.dart';

class _NoContacts extends ContactsController {
  @override
  Stream<List<UnifiedContact>> build() => Stream.value(const []);
}

class _ProfileScreen {
  _ProfileScreen(
    this.tester, {
    this.room,
    this.user,
    this.hasFullProfile = false,
    this.width = 800,
    this.theme,
    this.sharedChatsCount = 0,
    this.onNewChatOpen,
    this.contact,
  });

  final ThemeData? theme;

  final double width;

  final PresentationContact? contact;

  PresentationContact? get presentationContact =>
      contact ??
      (hasFullProfile
          ? const PresentationContact(
              matrixId: '@bob:example.org',
              displayName: 'Bob Test',
            )
          : null);

  final int sharedChatsCount;

  final VoidCallback? onNewChatOpen;

  final bool hasFullProfile;

  final Room? room;

  final User? user;

  static const double itemHeight = 60;

  final WidgetTester tester;

  Rect get body => tester.getRect(find.byType(Scaffold));

  Rect get tabs => tester.getRect(find.byType(TabBar));

  Rect get firstItem => tester.getRect(find.text('item 0'));

  Finder get header => find.byType(ChatProfileInfoAppBarView);

  Future<void> pump({int itemCount = 100}) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final userInfo = ValueNotifier<Either<Failure, Success>>(
      hasFullProfile
          ? Right(
              GetUserInfoSuccess(
                const UserInfo(emails: ['bob@example.org'], phones: ['1']),
              ),
            )
          : const Left(NoUserIdFailure()),
    );
    final isBlocked = ValueNotifier(false);
    final blockLoading = ValueNotifier<bool?>(null);
    addTearDown(userInfo.dispose);
    addTearDown(isBlocked.dispose);
    addTearDown(blockLoading.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          contactsControllerProvider.overrideWith(_NoContacts.new),
          personPresenceProvider('@bob:example.org').overrideWith(
            (ref) => Stream.value(
              const PersonPresence(status: PresenceStatus.online),
            ),
          ),
          mobileNotificationsRepositoryProvider.overrideWithValue(
            FakeMobileNotificationsRepository(),
          ),
          directChatEncryptionControllerProvider(
            '!dm:example.org',
          ).overrideWithBuild(
            (_, _) => Stream.value(
              const RoomEncryption(isEncrypted: false, canEnable: true),
            ),
          ),
          sharedChatsProvider(
            '@bob:example.org',
          ).overrideWith((ref) => Stream.value(_sharedChats(sharedChatsCount))),
        ],
        child: MaterialApp(
          theme: theme,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: DefaultTabController(
              length: 1,
              child: NestedScrollView(
                physics: const ClampingScrollPhysics(),
                headerSliverBuilder: (_, innerBoxIsScrolled) => [
                  ChatProfileInfoAppBar(
                    userInfoNotifier: userInfo,
                    room: room,
                    user: user,
                    presentationContact: presentationContact,
                    isDraftInfo: false,
                    tabList: const [ChatDetailsPage.media],
                    isBlockedUserNotifier: isBlocked,
                    blockUserLoadingNotifier: blockLoading,
                    innerBoxIsScrolled: innerBoxIsScrolled,
                    onMessage: () {},
                    onSearch: () {},
                    onNewChatOpen: onNewChatOpen,
                  ),
                ],
                body: _items(itemCount),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget _items(int count) {
    return Padding(
      padding: ChatDetailViewStyle.paddingTabBarView,
      child: CustomScrollView(
        slivers: [
          SliverList.builder(
            itemCount: count,
            itemBuilder: (_, index) =>
                SizedBox(height: itemHeight, child: Text('item $index')),
          ),
        ],
      ),
    );
  }

  Future<void> scroll(double dy) async {
    await tester.dragFrom(body.center, Offset(0, dy));
    await tester.pumpAndSettle();
  }

  Future<void> collapse() async {
    for (var swipe = 0; swipe < 10 && tabs.top > body.top; swipe++) {
      await scroll(-300);
    }
    expect(tabs.top, body.top);
  }
}

List<SharedChat> _sharedChats(int count) => [
  for (var i = 0; i < count; i++)
    sharedChatFixture(roomId: '!$i:example.org', name: 'Room $i'),
];

class _Bob extends Fake implements User {
  @override
  String get id => '@bob:example.org';

  @override
  Uri? get avatarUrl => null;

  @override
  String calcDisplayname({
    bool? formatLocalpart,
    bool? mxidLocalPartFallback,
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  }) => 'Bob';
}

Future<double> _headerGrowthWithThreeSharedChats(
  WidgetTester tester, {
  bool hasFullProfile = false,
  User? user,
}) async {
  Future<double> tabsTopWith(int sharedChatsCount) async {
    final screen = _ProfileScreen(
      tester,
      room: _room(isDirectChat: true),
      hasFullProfile: hasFullProfile,
      user: user,
      sharedChatsCount: sharedChatsCount,
    );
    await screen.pump();
    return screen.tabs.top;
  }

  final tabsTopWithoutChats = await tabsTopWith(0);
  await tester.pumpWidget(const SizedBox());
  return await tabsTopWith(3) - tabsTopWithoutChats;
}

void _sharedChatsWiringTests() {
  for (final (profile, hasFullProfile, contact, user) in [
    ('a contact', true, null, null),
    (
      'a contact without Matrix ID',
      false,
      const PresentationContact(displayName: 'Bob'),
      _Bob(),
    ),
    ('a member', false, null, _Bob()),
  ]) {
    testWidgets('$profile lets its shared chats close contact info first', (
      tester,
    ) async {
      getIt.registerSingleton(ResponsiveUtils());
      addTearDown(() => getIt.unregister<ResponsiveUtils>());
      void closeContactInfo() {}
      final screen = _ProfileScreen(
        tester,
        room: _room(isDirectChat: true),
        hasFullProfile: hasFullProfile,
        contact: contact,
        user: user,
        sharedChatsCount: 1,
        onNewChatOpen: closeContactInfo,
      );

      await screen.pump();

      expect(
        tester
            .widget<SharedChatsSection>(find.byType(SharedChatsSection))
            .onNewChatOpen,
        closeContactInfo,
      );
    });
  }
}

void _sharedChatsTests() {
  testWidgets('the header grows by the height of the shared chats', (
    tester,
  ) async {
    getIt.registerSingleton(ResponsiveUtils());
    addTearDown(() => getIt.unregister<ResponsiveUtils>());

    final growth = await _headerGrowthWithThreeSharedChats(
      tester,
      hasFullProfile: true,
    );

    expect(find.text('Chats in common'), findsOneWidget);
    expect(find.text('Room 2'), findsOneWidget);
    expect(growth, tester.getSize(find.byType(SharedChatsSection)).height);
  });

  testWidgets('large text leaves no blank space below the shared chats', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.1;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final growth = await _headerGrowthWithThreeSharedChats(
      tester,
      user: _Bob(),
    );

    expect(growth, tester.getSize(find.byType(SharedChatsSection)).height);
  });

  testWidgets('a member without a contact shows the chats shared with them', (
    tester,
  ) async {
    final growth = await _headerGrowthWithThreeSharedChats(
      tester,
      user: _Bob(),
    );

    expect(find.text('Room 2'), findsOneWidget);
    expect(growth, tester.getSize(find.byType(SharedChatsSection)).height);
  });

  testWidgets('a profile without a Matrix ID shows no shared chats', (
    tester,
  ) async {
    final screen = _ProfileScreen(
      tester,
      room: _room(isDirectChat: true),
      sharedChatsCount: 3,
    );

    await screen.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Chats in common'), findsNothing);
  });

  testWidgets('every shared chat fits above the tabs', (tester) async {
    getIt.registerSingleton(ResponsiveUtils());
    addTearDown(() => getIt.unregister<ResponsiveUtils>());
    final screen = _ProfileScreen(
      tester,
      room: _room(isDirectChat: true),
      hasFullProfile: true,
      sharedChatsCount: 30,
    );

    await screen.pump();

    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(ChatProfileInfoDetails)).bottom,
      lessThanOrEqualTo(screen.tabs.top),
    );
  });
}

MockRoom _room({required bool isDirectChat}) {
  final room = MockRoom();
  when(room.id).thenReturn('!dm:example.org');
  when(room.isDirectChat).thenReturn(isDirectChat);
  return room;
}

void _mobileNotificationsTests() {
  testWidgets('a direct chat has a mobile notifications switch in the header', (
    tester,
  ) async {
    final screen = _ProfileScreen(tester, room: _room(isDirectChat: true));

    await screen.pump();

    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(RoomMobileNotificationsSwitch)).bottom,
      lessThanOrEqualTo(screen.tabs.top),
    );
  });

  testWidgets('a direct chat has an encryption switch in the header', (
    tester,
  ) async {
    final screen = _ProfileScreen(tester, room: _room(isDirectChat: true));

    await screen.pump();

    expect(find.text('End-to-end encryption'), findsOneWidget);
    expect(
      tester.getRect(find.byType(DirectChatEncryptionSwitch)).bottom,
      lessThanOrEqualTo(screen.tabs.top),
    );
  });

  for (final scale in [1.0, 2.0, 3.0]) {
    testWidgets('the longest direct chat profile still fits above the tabs '
        'at text scale $scale', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      getIt.registerSingleton(ResponsiveUtils());
      addTearDown(() => getIt.unregister<ResponsiveUtils>());
      final screen = _ProfileScreen(
        tester,
        room: _room(isDirectChat: true),
        hasFullProfile: true,
      );

      await screen.pump();

      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(ChatProfileInfoDetails)).bottom,
        lessThanOrEqualTo(screen.tabs.top),
      );
    });
  }

  for (final (width, scale) in largeTextScreens) {
    testWidgets('the contact initials stay inside their circle '
        'at $width dp, text scale $scale', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      getIt.registerSingleton(ResponsiveUtils());
      addTearDown(() => getIt.unregister<ResponsiveUtils>());
      final screen = _ProfileScreen(
        tester,
        room: _room(isDirectChat: true),
        hasFullProfile: true,
        width: width,
      );

      await screen.pump();
      tester.takeException();

      tester.expectInitialsInsideAvatar(find.text('BT'));
    });
  }

  testWidgets('a contact opened from a group has no switch', (tester) async {
    final screen = _ProfileScreen(tester, room: _room(isDirectChat: false));

    await screen.pump();

    expect(find.byType(RoomMobileNotificationsSwitch), findsNothing);
    expect(find.byType(DirectChatEncryptionSwitch), findsNothing);
  });
}

Future<double> _avatarToNameGap(WidgetTester tester, double scale) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  await tester.pumpWidget(const SizedBox());
  final screen = _ProfileScreen(
    tester,
    room: _room(isDirectChat: true),
    hasFullProfile: true,
    width: 402,
    theme: appTextTheme(),
  );
  await screen.pump();
  tester.takeException();
  final avatar = find.descendant(
    of: find.byType(SecondaryAvatar),
    matching: find.byType(ClipRRect),
  );
  expect(find.textContaining('Online'), findsOneWidget);
  return tester.getRect(find.text('Bob Test')).top -
      tester.getRect(avatar).bottom;
}

void _headerSpacingTests() {
  testWidgets('at 402 dp and text scale 3.12 the name is no further from the '
      'avatar than at scale 1', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    getIt.registerSingleton(ResponsiveUtils());
    addTearDown(() => getIt.unregister<ResponsiveUtils>());
    final usual = await _avatarToNameGap(tester, 1);

    final enlarged = await _avatarToNameGap(tester, 3.12);

    expect(enlarged, inInclusiveRange(0, usual + 8));
  });
}

void main() {
  setUpAll(loadAppFont);

  group('ChatProfileInfoAppBar', () {
    _headerSpacingTests();
    _mobileNotificationsTests();
    _collapseTests();
    _scrollTests();
    _sharedChatsTests();
    _sharedChatsWiringTests();
  });
}

void _collapseTests() {
  testWidgets('the first item starts right below the tabs', (tester) async {
    final screen = _ProfileScreen(tester);

    await screen.pump();

    expect(screen.firstItem.top, closeTo(screen.tabs.bottom, 1));
  });

  testWidgets('scrolling the list collapses the header to the tabs', (
    tester,
  ) async {
    final screen = _ProfileScreen(tester);
    await screen.pump();

    await screen.collapse();

    expect(screen.tabs.top, screen.body.top);
    expect(screen.header.hitTestable(), findsNothing);
  });

  testWidgets('a short list stays below the collapsed tabs', (tester) async {
    final screen = _ProfileScreen(tester);
    await screen.pump(itemCount: 3);

    await screen.collapse();
    await screen.scroll(-300);

    expect(screen.firstItem.top, greaterThanOrEqualTo(screen.tabs.bottom));
  });
}

void _scrollTests() {
  testWidgets('the header scrolls with the list, at the same speed', (
    tester,
  ) async {
    final screen = _ProfileScreen(tester);
    await screen.pump();
    final headerAtRest = tester.getRect(screen.header);
    final tabsAtRest = screen.tabs;

    await screen.scroll(-200);

    expect(tester.getRect(screen.header).top, headerAtRest.top - 200);
    expect(screen.tabs.top, tabsAtRest.top - 200);
  });

  testWidgets('scrolling back up mid-list keeps the header away', (
    tester,
  ) async {
    final screen = _ProfileScreen(tester);
    await screen.pump();
    await screen.collapse();
    await screen.scroll(-300);

    await screen.scroll(100);

    expect(screen.tabs.top, screen.body.top);
    expect(screen.header.hitTestable(), findsNothing);
  });

  testWidgets('scrolling back to the top shows the header again', (
    tester,
  ) async {
    final screen = _ProfileScreen(tester);
    await screen.pump();
    final tabsAtRest = screen.tabs;
    await screen.collapse();
    await screen.scroll(-300);

    for (var i = 0; i < 6; i++) {
      await screen.scroll(300);
    }

    expect(screen.tabs, tabsAtRest);
    expect(screen.header.hitTestable(), findsOneWidget);
  });
}
