import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:provider/provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/twake_welcome/twake_welcome.dart';
import 'package:twake_chat/providers/login_sessions_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

import '../../providers/fake_login_sessions.dart';

class _FakeMatrixState extends Fake implements MatrixState {
  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

const _said =
    'Your session has ended on the server. Sign in again to continue.';

Future<void> _pumpWelcome(
  WidgetTester tester, {
  required bool ended,
  ValueNotifier<bool>? onWelcome,
  ValueNotifier<bool>? endedLater,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        loginSessionsProvider.overrideWithValue(
          FakeLoginSessions(
            loginClient: () async => throw UnimplementedError(),
          ),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        builder: (context, child) => Provider<MatrixState>.value(
          value: _FakeMatrixState(),
          child: child,
        ),
        home: ValueListenableBuilder<bool>(
          valueListenable: onWelcome ?? ValueNotifier(true),
          builder: (_, showWelcome, _) => showWelcome
              ? ValueListenableBuilder<bool>(
                  valueListenable: endedLater ?? ValueNotifier(ended),
                  builder: (_, sessionEnded, _) =>
                      TwakeWelcome(sessionEnded: sessionEnded),
                )
              : const Scaffold(body: Text('signed in')),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUp(() => getIt.registerSingleton(ResponsiveUtils()));

  tearDown(() => GetIt.I.reset());

  testWidgets('a session the server ended is explained until it is closed, '
      'with a way to sign in again', (tester) async {
    await _pumpWelcome(tester, ended: true);
    await tester.pump(const Duration(seconds: 30));

    expect(find.text(_said), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(TwakeToast.actionKey),
        matching: find.text('Sign in'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(TwakeToast.closeKey));
    await tester.pumpAndSettle();
    expect(find.text(_said), findsNothing);
  });

  testWidgets('the explanation goes away with the welcome screen', (
    tester,
  ) async {
    final onWelcome = ValueNotifier(true);
    addTearDown(onWelcome.dispose);
    await _pumpWelcome(tester, ended: true, onWelcome: onWelcome);
    expect(find.text(_said), findsOneWidget);

    onWelcome.value = false;
    await tester.pumpAndSettle();

    expect(find.text('signed in'), findsOneWidget);
    expect(find.text(_said), findsNothing);
  });

  testWidgets('the explanation goes away with the welcome screen when '
      'animations are off', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final onWelcome = ValueNotifier(true);
    addTearDown(onWelcome.dispose);
    await _pumpWelcome(tester, ended: true, onWelcome: onWelcome);
    expect(find.text(_said), findsOneWidget);

    onWelcome.value = false;
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('signed in'), findsOneWidget);
    expect(find.text(_said), findsNothing);
  });

  testWidgets('a later toast stays when the welcome screen goes away', (
    tester,
  ) async {
    final onWelcome = ValueNotifier(true);
    final endedLater = ValueNotifier(false);
    addTearDown(onWelcome.dispose);
    addTearDown(endedLater.dispose);
    await _pumpWelcome(
      tester,
      ended: false,
      onWelcome: onWelcome,
      endedLater: endedLater,
    );
    BuildContext welcome() => tester.element(find.byType(TwakeWelcome));
    TwakeSnackBar.show(welcome(), 'earlier');
    await tester.pumpAndSettle();

    // The notice queues behind the leaving toast, and the later one drops it.
    endedLater.value = true;
    await tester.pump();
    await tester.pump();
    TwakeSnackBar.show(welcome(), 'later');
    onWelcome.value = false;
    await tester.pumpAndSettle();

    expect(find.text(_said), findsNothing);
    expect(find.text('later'), findsOneWidget);
  });

  testWidgets('a welcome screen that stays is told the session ended', (
    tester,
  ) async {
    final endedLater = ValueNotifier(false);
    addTearDown(endedLater.dispose);
    await _pumpWelcome(tester, ended: false, endedLater: endedLater);
    expect(find.text(_said), findsNothing);

    endedLater.value = true;
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(_said), findsOneWidget);
    await tester.tap(find.byKey(TwakeToast.closeKey));
    await tester.pumpAndSettle();
  });

  testWidgets('the welcome screen says nothing after any other logout', (
    tester,
  ) async {
    await _pumpWelcome(tester, ended: false);

    expect(find.text(_said), findsNothing);
  });
}
