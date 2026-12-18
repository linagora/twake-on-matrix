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
}
