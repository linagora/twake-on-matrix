import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/optimistic_action.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

class _Change {
  _Change({this.refusals = 0});

  int refusals;
  final List<String> calls = [];

  OptimisticChange get change => OptimisticChange(
    apply: () async => calls.add('apply'),
    send: () async {
      calls.add('send');
      if (refusals > 0) {
        refusals--;
        throw Exception('refused');
      }
    },
    rollback: () async => calls.add('rollback'),
  );
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDown(() => GetIt.instance.reset());

  Future<BuildContext> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(body: SizedBox.expand()),
      ),
    );
    return tester.element(find.byType(SizedBox).last);
  }

  Finder errorToast() => find.text('The change could not be saved.');

  testWidgets('accepted changes show no toast and are not rolled back', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    final first = _Change();
    final second = _Change();

    await runOptimistic(context, [first.change, second.change]);
    await tester.pumpAndSettle();

    expect(first.calls, ['apply', 'send']);
    expect(second.calls, ['apply', 'send']);
    expect(errorToast(), findsNothing);
  });

  testWidgets('applies every change before sending the first one', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    final calls = <String>[];

    await runOptimistic(context, [
      for (final name in ['a', 'b'])
        OptimisticChange(
          apply: () async => calls.add('apply $name'),
          send: () async => calls.add('send $name'),
          rollback: () async {},
        ),
    ]);

    expect(calls, ['apply a', 'apply b', 'send a', 'send b']);
  });

  testWidgets(
    'rolls back only the refused change and retries only it on Retry',
    (tester) async {
      final context = await pumpApp(tester);
      final accepted = _Change();
      final refused = _Change(refusals: 1);

      await runOptimistic(context, [accepted.change, refused.change]);
      await tester.pumpAndSettle();

      expect(accepted.calls, ['apply', 'send']);
      expect(refused.calls, ['apply', 'send', 'rollback']);
      expect(errorToast(), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.byKey(TwakeToast.actionKey));
      await tester.pumpAndSettle();

      expect(accepted.calls, ['apply', 'send']);
      expect(refused.calls, ['apply', 'send', 'rollback', 'apply', 'send']);
      expect(errorToast(), findsNothing);
    },
  );

  testWidgets('the error toast stays until it is closed', (tester) async {
    final context = await pumpApp(tester);

    await runOptimistic(context, [_Change(refusals: 1).change]);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));

    expect(errorToast(), findsOneWidget);
  });
}
