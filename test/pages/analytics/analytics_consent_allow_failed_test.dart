import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

import 'support/consent_harness.dart';
import 'support/prompt_harness.dart';

/// Allow tapped in the sheet while the write fails (offline). The prompt asks
/// once per account and run: each spec has an account of its own.
void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  Future<ConsentHarness> allowOffline(
    WidgetTester tester,
    String userId,
  ) async {
    final harness = ConsentHarness(userId: userId)
      ..store.failWritesWith = Exception('offline');
    await runPromptAfterFirstSync(tester, harness);
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    return harness;
  }

  testWidgets('an Allow that cannot be saved says so in the app toast, with '
      'a retry', (tester) async {
    await allowOffline(tester, '@toast:example.com');

    expect(tester.takeException(), isNull);
    expect(
      find.widgetWithText(
        TwakeToast,
        'Your choice could not be saved. Try again.',
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(TwakeToast, 'Retry'), findsOneWidget);
  });

  testWidgets('the retry of the toast answers again for that account', (
    tester,
  ) async {
    final harness = await allowOffline(tester, '@retry:example.com');
    harness.store.failWritesWith = null;

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(harness.store.writes.map((c) => c.granted), [true]);
    expect(harness.service.granted, isTrue);
    await harness.service.flush();
  });

  testWidgets('after a switch of account, the retry writes nothing', (
    tester,
  ) async {
    final asked = await allowOffline(tester, '@asked-offline:example.com');
    final other = ConsentHarness(userId: '@switched-offline:example.com');
    await asked.switchTo(tester, other);
    asked.store.failWritesWith = null;

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(asked.store.writes, isEmpty);
    expect(other.store.writes, isEmpty);
  });
}
