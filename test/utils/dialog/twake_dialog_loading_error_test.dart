import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/dialog/loading_dialog_result.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/widgets/twake_app.dart';

class _LoadingDialogRobot {
  _LoadingDialogRobot(this.tester);

  final WidgetTester tester;

  Future<LoadingDialogResult<void>>? result;

  Future<void> run(Future<void> Function() future) async {
    await start(future);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> start(Future<void> Function() future) async {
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
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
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
  group('showFutureLoadingDialogFullScreen loading', () {
    testWidgets('Back keeps the dialog open until the future settles', (
      tester,
    ) async {
      final robot = _LoadingDialogRobot(tester);
      final work = Completer<void>();
      var settled = false;

      await robot.start(() => work.future);
      robot.result!.then((_) => settled = true);

      await tester.binding.handlePopRoute();
      await robot.settle();

      expect(find.byType(ProgressDialog), findsOneWidget);
      expect(settled, isFalse);

      work.complete();
      await robot.settle();

      expect(find.byType(ProgressDialog), findsNothing);
      expect(settled, isTrue);
    });

    testWidgets('Escape keeps the dialog open until the future settles', (
      tester,
    ) async {
      final robot = _LoadingDialogRobot(tester);
      final work = Completer<void>();

      await robot.start(() => work.future);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await robot.settle();

      expect(find.byType(ProgressDialog), findsOneWidget);

      work.complete();
      await robot.settle();

      expect(find.byType(ProgressDialog), findsNothing);
    });

    testWidgets('returns the result and closes the dialog on success', (
      tester,
    ) async {
      TwakeApp.routerKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: TwakeApp.routerKey,
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: const Text('home'),
        ),
      );
      final work = Completer<int>();

      final result = TwakeDialog.showFutureLoadingDialogFullScreen(
        future: () => work.future,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(ProgressDialog), findsOneWidget);

      work.complete(42);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byType(ProgressDialog), findsNothing);
      expect(find.text('home'), findsOneWidget);
      final outcome = await result;
      expect(outcome.result, 42);
      expect(outcome.error, isNull);
    });

    testWidgets('returns the error and closes the dialog on failure', (
      tester,
    ) async {
      final robot = _LoadingDialogRobot(tester);
      final error = Exception('boom');

      await robot.run(() async => throw error);

      expect(find.byType(ProgressDialog), findsNothing);
      await tester.tap(find.text('Close'));
      await robot.settle();
      final outcome = await robot.result!;
      expect(outcome.error, error);
      expect(outcome.stackTrace, isNotNull);
    });

    testWidgets('leaves the page pushed above the dialog in place', (
      tester,
    ) async {
      final robot = _LoadingDialogRobot(tester);
      final work = Completer<void>();

      await robot.start(() => work.future);
      TwakeApp.routerKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Text('above')),
      );
      await robot.settle();

      work.complete();
      await robot.settle();

      expect(find.text('above'), findsOneWidget);
      expect(find.byType(ProgressDialog, skipOffstage: false), findsNothing);
    });
  });
}
