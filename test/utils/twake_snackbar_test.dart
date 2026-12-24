import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

Future<void> _pumpAndShow(
  WidgetTester tester,
  void Function(BuildContext context) show,
) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => show(context),
            child: const Text('Show'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Show'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  testWidgets('shows the message in a toast that closes after 6 s', (
    tester,
  ) async {
    await _pumpAndShow(
      tester,
      (context) => TwakeSnackBar.show(context, 'Link copied'),
    );

    final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.duration, const Duration(seconds: 6));
    expect(snackBar.persist, isFalse);
    expect(snackBar.backgroundColor, Colors.transparent);
    expect(find.widgetWithText(TwakeToast, 'Link copied'), findsOneWidget);
  });

  testWidgets('keeps a duration given by the caller', (tester) async {
    await _pumpAndShow(
      tester,
      (context) => TwakeSnackBar.show(
        context,
        'Copied',
        duration: const Duration(seconds: 2),
      ),
    );

    expect(
      tester.widget<SnackBar>(find.byType(SnackBar)).duration,
      const Duration(seconds: 2),
    );
  });

  testWidgets('keeps an error with an action until it is closed', (
    tester,
  ) async {
    await _pumpAndShow(
      tester,
      (context) => TwakeSnackBar.show(
        context,
        "Couldn't pin the chat",
        kind: TwakeToastKind.error,
        action: TwakeToastAction(label: 'Retry', onPressed: () {}),
      ),
    );

    expect(tester.widget<SnackBar>(find.byType(SnackBar)).persist, isTrue);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.byType(TwakeToast), findsOneWidget);
  });

  for (final (end, run) in <(String, void Function(BuildContext))>[
    ('closes', (_) {}),
    (
      'is replaced before it is seen, and the later one closes',
      (context) {
        TwakeSnackBar.show(context, 'never seen');
        TwakeSnackBar.show(context, 'last');
      },
    ),
  ]) {
    testWidgets('tells when no toast is left once a toast $end', (
      tester,
    ) async {
      var isClear = false;
      await _pumpAndShow(tester, (context) {
        TwakeSnackBar.show(context, 'first');
        unawaited(TwakeSnackBar.whenNoneLeft().then((_) => isClear = true));
      });
      run(tester.element(find.text('Show')));
      await tester.pumpAndSettle();
      expect(isClear, isFalse);

      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.byType(TwakeToast), findsNothing);
      expect(isClear, isTrue);
    });
  }

  testWidgets('waits for the later toast when a screen reader is on', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    var isClear = false;
    await _pumpAndShow(tester, (context) {
      TwakeSnackBar.show(context, 'first');
      unawaited(TwakeSnackBar.whenNoneLeft().then((_) => isClear = true));
    });

    TwakeSnackBar.show(tester.element(find.text('Show')), 'last');
    await tester.pumpAndSettle();
    expect(find.text('last'), findsOneWidget);
    expect(isClear, isFalse);

    await tester.tap(find.byKey(TwakeToast.closeKey));
    await tester.pumpAndSettle();
    expect(isClear, isTrue);
  });

  testWidgets('tells that no toast is left when a waiting one is '
      'dismissed', (tester) async {
    var isClear = false;
    await _pumpAndShow(
      tester,
      (context) => TwakeSnackBar.show(context, 'first'),
    );
    final context = tester.element(find.text('Show'));
    final waiting = TwakeSnackBar.show(context, 'never seen')!;
    unawaited(TwakeSnackBar.whenNoneLeft().then((_) => isClear = true));

    TwakeSnackBar.dismiss(ScaffoldMessenger.of(context), waiting);
    await tester.pumpAndSettle();

    expect(find.byType(TwakeToast), findsNothing);
    expect(isClear, isTrue);
  });

  testWidgets('tells that no toast is left when the screen that showed it in '
      'its own ScaffoldMessenger closes', (tester) async {
    var isClear = false;
    await _pumpAndShow(
      tester,
      (context) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const ScaffoldMessenger(
            child: Scaffold(body: Text('own messenger')),
          ),
        ),
      ),
    );
    final scoped = tester.element(find.text('own messenger'));
    TwakeSnackBar.show(scoped, 'first');
    unawaited(TwakeSnackBar.whenNoneLeft().then((_) => isClear = true));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    expect(isClear, isFalse);

    Navigator.of(scoped).pop();
    await tester.pumpAndSettle();
    expect(find.byType(TwakeToast), findsNothing);
    expect(isClear, isTrue);
  });

  testWidgets('tells that no toast is left when the messenger closes before '
      'the last toast was seen', (tester) async {
    var isClear = false;
    await _pumpAndShow(
      tester,
      (context) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const ScaffoldMessenger(
            child: Scaffold(body: Text('own messenger')),
          ),
        ),
      ),
    );
    final scoped = tester.element(find.text('own messenger'));
    TwakeSnackBar.show(scoped, 'first');
    await tester.pumpAndSettle();
    TwakeSnackBar.show(scoped, 'never seen');
    unawaited(TwakeSnackBar.whenNoneLeft().then((_) => isClear = true));
    await tester.pump();
    expect(isClear, isFalse);

    Navigator.of(scoped).removeRoute(ModalRoute.of(scoped)!);
    await tester.pumpAndSettle();
    expect(find.byType(TwakeToast), findsNothing);
    expect(isClear, isTrue);
  });

  testWidgets('waits for the toast of the app when another messenger '
      'closes', (tester) async {
    var isClear = false;
    await _pumpAndShow(
      tester,
      (context) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const ScaffoldMessenger(
            child: Scaffold(body: Text('own messenger')),
          ),
        ),
      ),
    );
    final app = tester.element(find.byType(Navigator));
    final scoped = tester.element(find.text('own messenger'));
    TwakeSnackBar.show(scoped, 'in the screen');
    await tester.pumpAndSettle();
    TwakeSnackBar.show(app, 'in the app');
    unawaited(TwakeSnackBar.whenNoneLeft().then((_) => isClear = true));

    Navigator.of(scoped).removeRoute(ModalRoute.of(scoped)!);
    await tester.pumpAndSettle();
    expect(find.text('in the app'), findsOneWidget);
    expect(isClear, isFalse);

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(isClear, isTrue);
  });

  testWidgets('waits for a toast that outlives the screen on top', (
    tester,
  ) async {
    var isClear = false;
    await _pumpAndShow(
      tester,
      (context) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('on top')),
        ),
      ),
    );
    final top = tester.element(find.text('on top'));
    TwakeSnackBar.show(top, 'first');
    unawaited(TwakeSnackBar.whenNoneLeft().then((_) => isClear = true));
    await tester.pumpAndSettle();

    Navigator.of(top).pop();
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    expect(isClear, isFalse);

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(isClear, isTrue);
  });

  testWidgets('hides the toast when its action runs', (tester) async {
    var retried = 0;
    await _pumpAndShow(
      tester,
      (context) => TwakeSnackBar.show(
        context,
        "Couldn't pin the chat",
        kind: TwakeToastKind.error,
        action: TwakeToastAction(label: 'Retry', onPressed: () => retried++),
      ),
    );

    await tester.tap(find.byKey(TwakeToast.actionKey));
    await tester.pumpAndSettle();
    expect(retried, 1);
    expect(find.byType(TwakeToast), findsNothing);
  });

  testWidgets('closes from its close button', (tester) async {
    await _pumpAndShow(
      tester,
      (context) => TwakeSnackBar.show(context, 'Link copied'),
    );

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(TwakeToast), findsNothing);
  });

  testWidgets('showError with a retry keeps an error toast and runs it once', (
    tester,
  ) async {
    var retries = 0;
    await _pumpAndShow(
      tester,
      (context) => TwakeSnackBar.showError(
        context,
        'Failed to unpin',
        onRetry: () => retries++,
      ),
    );

    final toast = tester.widget<TwakeToast>(find.byType(TwakeToast));
    expect(toast.kind, TwakeToastKind.error);
    expect(toast.isPersistent, isTrue);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(retries, 1);
    expect(find.byType(TwakeToast), findsNothing);
  });

  testWidgets('showError without a retry offers no action', (tester) async {
    await _pumpAndShow(
      tester,
      (context) => TwakeSnackBar.showError(context, 'Something went wrong'),
    );

    final toast = tester.widget<TwakeToast>(find.byType(TwakeToast));
    expect(toast.kind, TwakeToastKind.error);
    expect(toast.action, isNull);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a toast requested after its screen is gone shows nothing and '
      'raises no error', (tester) async {
    late BuildContext gone;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              gone = context;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));

    final shown = TwakeSnackBar.show(gone, 'Link copied');

    expect(shown, isNull);
    expect(find.byType(TwakeToast), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a toast requested where there is no ScaffoldMessenger shows '
      'nothing and raises no error', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );

    final shown = TwakeSnackBar.show(context, 'Link copied');

    expect(shown, isNull);
    expect(tester.takeException(), isNull);
  });
}
