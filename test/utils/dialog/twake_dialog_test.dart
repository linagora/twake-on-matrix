import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/style/linagora_text_theme.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';

class _ConfirmDialogRobot {
  _ConfirmDialogRobot(this.tester);

  final WidgetTester tester;

  Future<ConfirmResult>? result;
  int onCloseCalls = 0;

  Finder get closeButton => find.descendant(
    of: find.byKey(TwakeDialog.showConfirmAlertDialogKey),
    matching: find.byType(IconButton),
  );

  Future<void> open({required bool showCloseButton}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => result = showConfirmAlertDialog(
              context: context,
              title: 'Delete message',
              message: 'Are you sure?',
              okLabel: 'Delete',
              cancelLabel: 'Cancel',
              showCloseButton: showCloseButton,
              onClose: () => onCloseCalls++,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }
}

class _LoadingDialogRobot {
  _LoadingDialogRobot(this.tester);

  final WidgetTester tester;

  Duration get transitionDuration =>
      (ModalRoute.of(tester.element(find.byType(ProgressDialog)))
              as TransitionRoute)
          .transitionDuration;

  double get dialogOpacity => tester
      .widget<FadeTransition>(
        find
            .ancestor(
              of: find.byType(ProgressDialog),
              matching: find.byType(FadeTransition),
            )
            .first,
      )
      .opacity
      .value;

  Future<void> open(void Function(BuildContext context) showDialog) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
  }
}

void main() {
  group('loading dialog transition', () {
    final loadingDialogs = <String, void Function(BuildContext)>{
      'showLoadingDialog': TwakeDialog.showLoadingDialog,
      'showLoadingTwakeWelcomeDialog':
          TwakeDialog.showLoadingTwakeWelcomeDialog,
    };

    for (final MapEntry(key: name, value: showDialog)
        in loadingDialogs.entries) {
      testWidgets('$name lasts TwakeThemes.animationDuration', (tester) async {
        final robot = _LoadingDialogRobot(tester);

        await robot.open(showDialog);

        expect(robot.transitionDuration, TwakeThemes.animationDuration);
      });

      testWidgets('$name fades in along TwakeThemes.animationCurve', (
        tester,
      ) async {
        final robot = _LoadingDialogRobot(tester);

        await robot.open(showDialog);
        await tester.pump(TwakeThemes.animationDuration * 0.25);

        expect(
          robot.dialogOpacity,
          closeTo(TwakeThemes.animationCurve.transform(0.25), 0.01),
        );
      });
    }
  });

  group('showConfirmAlertDialog close button', () {
    testWidgets('is hidden when showCloseButton is false', (tester) async {
      final robot = _ConfirmDialogRobot(tester);

      await robot.open(showCloseButton: false);

      expect(find.text('Delete message'), findsOneWidget);
      expect(robot.closeButton, findsNothing);
    });

    testWidgets('is shown and cancels the dialog when showCloseButton is '
        'true', (tester) async {
      final robot = _ConfirmDialogRobot(tester);

      await robot.open(showCloseButton: true);
      expect(robot.closeButton, findsOneWidget);

      await tester.tap(robot.closeButton);
      await tester.pumpAndSettle();

      expect(find.text('Delete message'), findsNothing);
      expect(await robot.result, ConfirmResult.cancel);
      expect(robot.onCloseCalls, 1);
    });
  });
}
