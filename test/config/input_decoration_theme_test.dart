import 'package:adaptive_dialog/adaptive_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:linagora_design_flutter/search/linagora_search_bar.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/chat/chat_input_row_mobile.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

Future<void> _pump(
  WidgetTester tester,
  Brightness brightness,
  Widget field,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Theme(
          data: TwakeThemes.buildTheme(context, brightness),
          child: Scaffold(body: field),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

InputDecoration _decoration(WidgetTester tester) =>
    tester.widget<InputDecorator>(find.byType(InputDecorator)).decoration;

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  for (final brightness in Brightness.values) {
    group('in the ${brightness.name} theme', () {
      testWidgets('the search bar paints one background', (tester) async {
        await _pump(
          tester,
          brightness,
          const LinagoraSearchBar(hintText: 'Search', clearTooltip: 'Clear'),
        );

        expect(_decoration(tester).filled, isNot(true));
      });

      testWidgets('the message composer paints one background', (tester) async {
        await _pump(
          tester,
          brightness,
          const ChatInputRowMobile(
            inputBar: TextField(decoration: InputDecoration(isDense: true)),
          ),
        );

        expect(_decoration(tester).filled, isNot(true));
      });

      testWidgets('an outlined field keeps its outline', (tester) async {
        await _pump(
          tester,
          brightness,
          const TextField(
            decoration: InputDecoration(border: OutlineInputBorder()),
          ),
        );

        final decoration = _decoration(tester);
        expect(decoration.border, isA<OutlineInputBorder>());
        expect(decoration.enabledBorder, isNull);
        expect(decoration.focusedBorder, isNull);
        expect(decoration.errorBorder, isNull);
      });

      testWidgets('a text input dialog fills its field', (tester) async {
        await _pump(
          tester,
          brightness,
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final _ = await showTextInputDialog(
                  context: context,
                  style: AdaptiveStyle.material,
                  builder: TwakeThemes.filledFields,
                  textFields: const [DialogTextField(hintText: 'Reason')],
                );
              },
              child: const Text('open'),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        expect(_decoration(tester).filled, isTrue);
      });
    });
  }
}
