import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/optimistic_action.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

import '../lenient_database.dart';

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
  final client = Client('first', database: LenientDatabase());
  final otherClient = Client('second', database: LenientDatabase());

  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDown(() {
    resetOptimisticQueue();
    return GetIt.instance.reset();
  });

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

    await runOptimistic(
      context,
      [first.change, second.change],
      client: client,
      canRetry: () => true,
    );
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

    await runOptimistic(
      context,
      [
        for (final name in ['a', 'b'])
          OptimisticChange(
            apply: () async => calls.add('apply $name'),
            send: () async => calls.add('send $name'),
            rollback: () async {},
          ),
      ],
      client: client,
      canRetry: () => true,
    );

    expect(calls, ['apply a', 'apply b', 'send a', 'send b']);
  });

  testWidgets(
    'rolls back only the refused change and retries only it on Retry',
    (tester) async {
      final context = await pumpApp(tester);
      final accepted = _Change();
      final refused = _Change(refusals: 1);

      await runOptimistic(
        context,
        [accepted.change, refused.change],
        client: client,
        canRetry: () => true,
      );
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

    await runOptimistic(
      context,
      [_Change(refusals: 1).change],
      client: client,
      canRetry: () => true,
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));

    expect(errorToast(), findsOneWidget);
  });

  testWidgets('a second run sends only after the first one is answered', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    final calls = <String>[];
    final firstAnswer = Completer<void>();
    OptimisticChange change(String name, Future<void> Function() send) =>
        OptimisticChange(
          apply: () async => calls.add('apply $name'),
          send: () async {
            calls.add('send $name');
            await send();
          },
          rollback: () async {},
        );

    final first = runOptimistic(
      context,
      [change('pin', () => firstAnswer.future)],
      client: client,
      canRetry: () => true,
    );
    final second = runOptimistic(
      context,
      [change('unpin', () async {})],
      client: client,
      canRetry: () => true,
    );
    await tester.pump();

    expect(calls, ['apply pin', 'apply unpin', 'send pin']);

    firstAnswer.complete();
    await Future.wait([first, second]);

    expect(calls, ['apply pin', 'apply unpin', 'send pin', 'send unpin']);
  });

  testWidgets('Retry sends nothing once canRetry is false', (tester) async {
    final context = await pumpApp(tester);
    final refused = _Change(refusals: 1);
    var canRetry = true;

    await runOptimistic(
      context,
      [refused.change],
      client: client,
      canRetry: () => canRetry,
    );
    await tester.pumpAndSettle();
    canRetry = false;
    await tester.tap(find.byKey(TwakeToast.actionKey));
    await tester.pumpAndSettle();

    expect(refused.calls, ['apply', 'send', 'rollback']);
  });

  testWidgets('a failing apply undoes it and the changes before it', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    final applied = _Change();
    final notSent = _Change();
    final calls = <String>[];

    await expectLater(
      runOptimistic(
        context,
        [
          applied.change,
          OptimisticChange(
            apply: () async => throw Exception('database'),
            send: () async {},
            rollback: () async => calls.add('rollback failing'),
          ),
          notSent.change,
        ],
        client: client,
        canRetry: () => true,
      ),
      throwsException,
    );

    expect(applied.calls, ['apply', 'rollback']);
    expect(calls, ['rollback failing']);
    expect(notSent.calls, isEmpty);
  });

  testWidgets('a failing rollback does not stop the rest of the batch', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    final later = _Change();

    await runOptimistic(
      context,
      [
        OptimisticChange(
          apply: () async {},
          send: () async => throw Exception('refused'),
          rollback: () async => throw Exception('database'),
        ),
        later.change,
      ],
      client: client,
      canRetry: () => true,
    );
    await tester.pumpAndSettle();

    expect(later.calls, ['apply', 'send']);
    expect(errorToast(), findsOneWidget);
  });

  testWidgets('runs send in call order even when an earlier apply is slow', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    final calls = <String>[];
    final slowApply = Completer<void>();

    final first = runOptimistic(
      context,
      [
        OptimisticChange(
          apply: () => slowApply.future,
          send: () async => calls.add('send pin'),
          rollback: () async {},
        ),
      ],
      client: client,
      canRetry: () => true,
    );
    final second = runOptimistic(
      context,
      [
        OptimisticChange(
          apply: () async {},
          send: () async => calls.add('send unpin'),
          rollback: () async {},
        ),
      ],
      client: client,
      canRetry: () => true,
    );
    await tester.pump();

    expect(calls, isEmpty);

    slowApply.complete();
    await Future.wait([first, second]);

    expect(calls, ['send pin', 'send unpin']);
  });

  testWidgets('a run whose apply fails still keeps the runs after it waiting', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    final calls = <String>[];
    final slowApply = Completer<void>();

    final first = runOptimistic(
      context,
      [
        OptimisticChange(
          apply: () => slowApply.future,
          send: () async => calls.add('send first'),
          rollback: () async {},
        ),
      ],
      client: client,
      canRetry: () => true,
    );
    final failing = runOptimistic(
      context,
      [
        OptimisticChange(
          apply: () async => throw Exception('database'),
          send: () async => calls.add('send failing'),
          rollback: () async {},
        ),
      ],
      client: client,
      canRetry: () => true,
    );
    await expectLater(failing, throwsException);
    final third = runOptimistic(
      context,
      [
        OptimisticChange(
          apply: () async {},
          send: () async => calls.add('send third'),
          rollback: () async {},
        ),
      ],
      client: client,
      canRetry: () => true,
    );
    await tester.pump();

    expect(calls, isEmpty);

    slowApply.complete();
    await Future.wait([first, third]);

    expect(calls, ['send first', 'send third']);
  });

  testWidgets('a run on another account does not wait for a hung send', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    final calls = <String>[];
    final hungAnswer = Completer<void>();

    final hung = runOptimistic(
      context,
      [
        OptimisticChange(
          apply: () async {},
          send: () => hungAnswer.future,
          rollback: () async {},
        ),
      ],
      client: client,
      canRetry: () => true,
    );
    await runOptimistic(
      context,
      [
        OptimisticChange(
          apply: () async {},
          send: () async => calls.add('send other account'),
          rollback: () async {},
        ),
      ],
      client: otherClient,
      canRetry: () => true,
    );

    expect(calls, ['send other account']);

    hungAnswer.complete();
    await hung;
  });
}
