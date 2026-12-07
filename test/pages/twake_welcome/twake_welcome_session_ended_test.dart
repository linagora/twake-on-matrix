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
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';

import '../../providers/fake_login_sessions.dart';

class _FakeMatrixState extends Fake implements MatrixState {
  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

void main() {
  const said =
      'Your session has ended on the server. Sign in again to continue.';

  setUp(() => getIt.registerSingleton(ResponsiveUtils()));

  tearDown(() => GetIt.I.reset());

  Future<void> pumpWelcome(
    WidgetTester tester, {
    required bool ended,
    ValueNotifier<bool>? onWelcome,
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
                ? TwakeWelcome(sessionEnded: ended)
                : const Scaffold(body: Text('signed in')),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('a session the server ended is explained until it is closed, '
      'with a way to sign in again', (tester) async {
    await pumpWelcome(tester, ended: true);
    await tester.pump(const Duration(seconds: 30));

    expect(find.text(said), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(TwakeToast.actionKey),
        matching: find.text('Sign in'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(TwakeToast.closeKey));
    await tester.pumpAndSettle();
    expect(find.text(said), findsNothing);
  });

  testWidgets('the explanation goes away with the welcome screen', (
    tester,
  ) async {
    final onWelcome = ValueNotifier(true);
    addTearDown(onWelcome.dispose);
    await pumpWelcome(tester, ended: true, onWelcome: onWelcome);
    expect(find.text(said), findsOneWidget);

    onWelcome.value = false;
    await tester.pumpAndSettle();

    expect(find.text('signed in'), findsOneWidget);
    expect(find.text(said), findsNothing);
  });

  testWidgets('the welcome screen says nothing after any other logout', (
    tester,
  ) async {
    await pumpWelcome(tester, ended: false);

    expect(find.text(said), findsNothing);
  });
}
