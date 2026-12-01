import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat_details/chat_details_group_actions_view.dart';

void main() {
  Future<void> pumpActions(WidgetTester tester, {VoidCallback? onShare}) async {
    final animationController = AnimationController(vsync: const TestVSync());
    addTearDown(animationController.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: ChatDetailsGroupActionsView(
            onSearch: () {},
            onShare: onShare,
            animationController: animationController,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows no Share tile without onShare', (tester) async {
    await pumpActions(tester);

    expect(find.text('Share'), findsNothing);
  });

  testWidgets('shows the Share tile with onShare', (tester) async {
    var shares = 0;
    await pumpActions(tester, onShare: () => shares++);

    expect(find.text('Share'), findsOneWidget);
    await tester.tap(find.text('Share'));
    expect(shares, 1);
  });
}
