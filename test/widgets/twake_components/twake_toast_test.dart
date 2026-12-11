import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/twake_ui/twake_ui_colors.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast_style.dart';

const _message = "Couldn't leave the chat";

Future<void> _pump(WidgetTester tester, Widget toast) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(padding: const EdgeInsets.all(12), child: toast),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  testWidgets('lays out icon, message, action and close', (tester) async {
    await _pump(
      tester,
      TwakeToast(
        message: _message,
        kind: TwakeToastKind.error,
        action: TwakeToastAction(label: 'Retry', onPressed: () {}),
        onClose: () {},
      ),
    );

    final toast = tester.getRect(find.byType(TwakeToast));
    final icon = tester.getRect(find.byIcon(Icons.error));
    final message = tester.getRect(find.text(_message));
    final action = tester.getRect(find.byKey(TwakeToast.actionKey));
    final close = tester.getRect(find.byKey(TwakeToast.closeKey));
    expect(toast.height, greaterThanOrEqualTo(48));
    expect(icon.left, toast.left + 16);
    expect(message.left, icon.right + 12);
    expect(action.left, greaterThanOrEqualTo(message.right));
    expect(close.left, greaterThanOrEqualTo(action.right));
    expect(close.right, toast.right - 4);
  });

  for (final (name, dark, opposite) in [
    ('light', false, TwakeUiColors.dark),
    ('dark', true, TwakeUiColors.light),
  ]) {
    testWidgets(
      'in the $name theme the toast is inverted and its icons use the '
      'opposite palette',
      (tester) async {
        for (final (kind, icon, color) in [
          (TwakeToastKind.info, Icons.info, opposite.info.main),
          (TwakeToastKind.success, Icons.check_circle, opposite.success.main),
          (TwakeToastKind.error, Icons.error, opposite.error.main),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) {
                  final themes = TwakeThemes.buildThemes(context);
                  return Theme(
                    data: dark ? themes.dark : themes.light,
                    child: Scaffold(
                      body: Center(
                        child: TwakeToast(message: _message, kind: kind),
                      ),
                    ),
                  );
                },
              ),
            ),
          );
          expect(tester.widget<Icon>(find.byIcon(icon)).color, color);
        }
        final background = tester
            .widgetList<Container>(
              find.descendant(
                of: find.byType(TwakeToast),
                matching: find.byType(Container),
              ),
            )
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .first
            .color;
        expect(background, opposite.background.defaultColor);
      },
    );
  }

  testWidgets('shows no icon without a kind', (tester) async {
    await _pump(tester, const TwakeToast(message: _message));

    expect(find.byType(Icon), findsNothing);
    expect(
      tester.getRect(find.text(_message)).left,
      tester.getRect(find.byType(TwakeToast)).left + 16,
    );
  });

  testWidgets('runs the action and the close callbacks', (tester) async {
    var retried = 0;
    var closed = 0;
    await _pump(
      tester,
      TwakeToast(
        message: _message,
        action: TwakeToastAction(label: 'Retry', onPressed: () => retried++),
        onClose: () => closed++,
        closeTooltip: 'Close',
      ),
    );

    await tester.tap(find.text('Retry'));
    await tester.tap(find.byTooltip('Close'));
    expect(retried, 1);
    expect(closed, 1);
  });

  testWidgets('keeps a short action at its natural width', (tester) async {
    await _pump(
      tester,
      TwakeToast(
        message: _message,
        action: TwakeToastAction(label: 'Retry', onPressed: () {}),
      ),
    );

    final label = tester.widget<Text>(find.text('Retry'));
    expect(label.maxLines, 1);
    expect(
      tester.getSize(find.byKey(TwakeToast.actionKey)).width,
      lessThan(TwakeToastStyle.actionMaxWidth),
    );
  });

  testWidgets('fits a long action at text scale 2 in a 334 wide toast', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 334,
                child: TwakeToast(
                  message: _message,
                  kind: TwakeToastKind.error,
                  action: TwakeToastAction(
                    label: 'Open the folder in Twake Drive',
                    onPressed: () {},
                  ),
                  onClose: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byKey(TwakeToast.actionKey)).width,
      lessThanOrEqualTo(TwakeToastStyle.actionMaxWidth),
    );
    expect(tester.getSize(find.text(_message)).width, greaterThan(334 / 4));
  });

  testWidgets('caps an info or success message at two lines', (tester) async {
    for (final kind in [TwakeToastKind.info, TwakeToastKind.success]) {
      await _pump(
        tester,
        TwakeToast(
          message: 'A long notice that keeps going. ' * 10,
          kind: kind,
        ),
      );

      final text = tester.widget<Text>(find.byType(Text));
      expect(text.maxLines, 2);
      expect(text.overflow, TextOverflow.ellipsis);
    }
  });

  testWidgets('shows the whole message of an error or a toast without a kind', (
    tester,
  ) async {
    final message = 'The server refused the request. ' * 10;
    await _pump(
      tester,
      TwakeToast(message: message, kind: TwakeToastKind.info),
    );
    final cappedHeight = tester.getSize(find.text(message)).height;

    for (final kind in [TwakeToastKind.error, null]) {
      await _pump(tester, TwakeToast(message: message, kind: kind));

      final text = tester.widget<Text>(find.text(message));
      expect(text.maxLines, isNull);
      expect(text.overflow, isNull);
      expect(
        tester.getSize(find.text(message)).height,
        greaterThan(cappedHeight),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('is a live region', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, const TwakeToast(message: _message));

    expect(
      tester.getSemantics(find.byType(TwakeToast)),
      containsSemantics(isLiveRegion: true),
    );
    handle.dispose();
  });

  test('an error with an action stays until closed', () {
    final retry = TwakeToastAction(label: 'Retry', onPressed: () {});
    final persistent = TwakeToast(
      message: _message,
      kind: TwakeToastKind.error,
      action: retry,
    );
    expect(persistent.isPersistent, isTrue);

    for (final toast in [
      const TwakeToast(message: _message),
      const TwakeToast(message: _message, kind: TwakeToastKind.error),
      TwakeToast(message: _message, action: retry),
    ]) {
      expect(toast.isPersistent, isFalse);
    }
  });
}
