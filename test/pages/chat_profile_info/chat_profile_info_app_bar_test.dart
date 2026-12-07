import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/chat_details_page_enum.dart';
import 'package:twake_chat/pages/chat_details/chat_details_view_style.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_app_bar.dart';
import 'package:twake_chat/pages/chat_profile_info/chat_profile_info_app_bar_view.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';

class _NoContacts extends ContactsController {
  @override
  Stream<List<UnifiedContact>> build() => Stream.value(const []);
}

class _ProfileScreen {
  _ProfileScreen(this.tester);

  static const double itemHeight = 60;

  final WidgetTester tester;

  Rect get body => tester.getRect(find.byType(Scaffold));

  Rect get tabs => tester.getRect(find.byType(TabBar));

  Rect get firstItem => tester.getRect(find.text('item 0'));

  Finder get header => find.byType(ChatProfileInfoAppBarView);

  Future<void> pump({int itemCount = 100}) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final userInfo = ValueNotifier<Either<Failure, Success>>(
      const Left(NoUserIdFailure()),
    );
    final isBlocked = ValueNotifier(false);
    final blockLoading = ValueNotifier<bool?>(null);
    addTearDown(userInfo.dispose);
    addTearDown(isBlocked.dispose);
    addTearDown(blockLoading.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [contactsControllerProvider.overrideWith(_NoContacts.new)],
        child: MaterialApp(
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
                    isDraftInfo: false,
                    tabList: const [ChatDetailsPage.media],
                    isBlockedUserNotifier: isBlocked,
                    blockUserLoadingNotifier: blockLoading,
                    innerBoxIsScrolled: innerBoxIsScrolled,
                    onMessage: () {},
                    onSearch: () {},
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

void main() {
  group('ChatProfileInfoAppBar', () {
    _collapseTests();
    _scrollTests();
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
