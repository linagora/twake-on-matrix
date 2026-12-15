import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/log_view.dart';
import 'package:twake_chat/widgets/twake_app.dart';

void main() {
  late GoRouter router;

  setUp(() => getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils()));

  tearDown(() => getIt.unregister<ResponsiveUtils>());

  Future<void> openLogsFromAboutDialog(WidgetTester tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'Twake Chat',
      packageName: 'twake_chat',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    router = GoRouter(
      navigatorKey: TwakeApp.routerKey,
      initialLocation: '/settings',
      routes: [
        GoRoute(
          path: '/settings',
          builder: (_, _) => const Scaffold(body: Text('settings')),
        ),
        $logsRoute,
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
      ),
    );
    PlatformInfos.showAboutDialogFullScreen();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Logs'));
    await tester.pumpAndSettle();
  }

  testWidgets('systemBack_onLogsOpenedFromAbout_returnsToSettings', (
    tester,
  ) async {
    // Arrange
    await openLogsFromAboutDialog(tester);
    expect(find.byType(LogViewer), findsOneWidget);

    // Act
    final handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // Assert
    expect(handled, isTrue);
    expect(find.byType(LogViewer), findsNothing);
    expect(find.text('settings'), findsOneWidget);
  });

  testWidgets('appBarBack_onLogsOpenedFromAbout_returnsToSettings', (
    tester,
  ) async {
    // Arrange
    await openLogsFromAboutDialog(tester);

    // Act
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // Assert
    expect(find.byType(LogViewer), findsNothing);
    expect(find.text('settings'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/settings');
  });
}
