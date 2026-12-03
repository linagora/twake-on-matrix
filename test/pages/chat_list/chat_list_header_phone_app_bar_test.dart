import 'package:linagora_design_flutter/search/linagora_search_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/twake_components/twake_header_account_avatar.dart';

import 'chat_list_header_test_harness.dart';

void main() {
  setUpHeaderTests();

  group('[ChatList] phone header without a search field', () {
    testWidgets('GIVEN a phone\n'
        'THEN the header has no search field', (tester) async {
      await HeaderHarness.pump(tester, const HeaderView.phone());

      expect(
        find.descendant(
          of: headerFinder,
          matching: find.byType(LinagoraSearchBar),
        ),
        findsNothing,
      );
    });

    testWidgets('GIVEN a wide screen\n'
        'THEN the header keeps its search field', (tester) async {
      await HeaderHarness.pump(tester, const HeaderView.wide());

      expect(
        find.descendant(
          of: headerFinder,
          matching: find.byType(LinagoraSearchBar),
        ),
        findsOneWidget,
      );
    });
  });

  group('[ChatList] app bar account avatar', () {
    testWidgets('GIVEN a phone\n'
        'THEN the app bar shows the account avatar', (tester) async {
      await HeaderHarness.pump(tester, const HeaderView.phone(roomCount: 0));

      expect(
        find.descendant(
          of: headerFinder,
          matching: find.byType(TwakeHeaderAccountAvatar),
        ),
        findsOneWidget,
      );
    });

    testWidgets('GIVEN a wide screen\n'
        'THEN the app bar has no avatar', (tester) async {
      await HeaderHarness.pump(tester, const HeaderView.wide());

      expect(
        find.descendant(
          of: headerFinder,
          matching: find.byType(TwakeHeaderAccountAvatar),
        ),
        findsNothing,
      );
    });
  });
}
