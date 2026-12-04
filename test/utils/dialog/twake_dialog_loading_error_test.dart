import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:future_loading_dialog/future_loading_dialog.dart';
import 'package:http/http.dart' as http;
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/widgets/twake_app.dart';

class _LoadingDialogRobot {
  _LoadingDialogRobot(this.tester);

  final WidgetTester tester;

  Future<LoadingDialogResult<void>>? result;

  Future<void> run(Future<void> Function() future) async {
    TwakeApp.routerKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: TwakeApp.routerKey,
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: const SizedBox(),
      ),
    );
    result = TwakeDialog.showFutureLoadingDialogFullScreen(future: future);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

void main() {
  group('showFutureLoadingDialogFullScreen error', () {
    testWidgets('shows the localized cause with a single Close button', (
      tester,
    ) async {
      final robot = _LoadingDialogRobot(tester);
      final error = http.ClientException(
        'SocketException: Connection refused (OS Error: Connection refused, '
        'errno = 61), address = localhost, port = 52310',
      );

      await robot.run(() async => throw error);

      expect(find.text('No connection to the server'), findsOneWidget);
      expect(find.textContaining('SocketException'), findsNothing);
      expect(find.text('Close'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      expect(find.text('Next'), findsNothing);

      await tester.tap(find.text('Close'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('No connection to the server'), findsNothing);
      expect((await robot.result)!.error, error);
    });

    testWidgets('returns the result without an error dialog on success', (
      tester,
    ) async {
      final robot = _LoadingDialogRobot(tester);

      await robot.run(() async {});

      expect(find.text('Close'), findsNothing);
      expect((await robot.result)!.error, isNull);
    });
  });
}
