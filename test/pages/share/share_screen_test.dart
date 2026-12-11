import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/pages/forward/forward_chat_row.dart';
import 'package:twake_chat/pages/share/share.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

import '../chat_list/chat_list_item_test.dart' show buildRoom, wrap;
import '../chat_list/chat_list_item_test.mocks.dart';

void main() {
  setUpAll(() {
    if (!GetIt.instance.isRegistered<ResponsiveUtils>()) {
      GetIt.instance.registerSingleton(ResponsiveUtils());
    }
  });

  Future<void> pumpShare(WidgetTester tester) async {
    final rooms = [
      buildRoom(name: 'Alice', id: '!alice:server.tld'),
      buildRoom(name: 'Bob', id: '!bob:server.tld'),
    ];
    final client = MockClient();
    when(client.rooms).thenReturn(rooms);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [matrixClientProvider.overrideWithValue(client)],
        child: wrap(const Share()),
      ),
    );
    await tester.pumpAndSettle();
  }

  ShareController controller(WidgetTester tester) =>
      tester.state<ShareController>(find.byType(Share));

  testWidgets('shows each chat as a forward row', (tester) async {
    await pumpShare(tester);

    expect(find.byType(ForwardChatRow), findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byType(ForwardChatRow),
        matching: find.text('Alice'),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Send'), findsNothing);
  });

  testWidgets('tapping a row selects that chat and offers to send', (
    tester,
  ) async {
    await pumpShare(tester);

    await tester.tap(
      find.ancestor(of: find.text('Bob'), matching: find.byType(InkWell)),
    );
    await tester.pumpAndSettle();

    expect(controller(tester).selectedChatNotifier.value, '!bob:server.tld');
    expect(
      tester
          .widgetList<Radio<String>>(find.byType(Radio<String>))
          .where((radio) => radio.groupValue == radio.value)
          .length,
      1,
    );
    expect(find.byTooltip('Send'), findsOneWidget);
  });
}
