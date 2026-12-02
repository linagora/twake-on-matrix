import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/center_loading_indicator.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';

Future<void> _pump(WidgetTester tester, Widget indicator) =>
    tester.pumpWidget(MaterialApp(home: Scaffold(body: indicator)));

void main() {
  testWidgets('draws a medium indicator for pagination by default', (
    tester,
  ) async {
    await _pump(tester, const CenterLoadingIndicator());

    expect(
      tester.getSize(find.byType(TwakeProgressIndicator)),
      const Size.square(24),
    );
  });

  testWidgets('draws a large indicator for the body of a page', (tester) async {
    await _pump(
      tester,
      const CenterLoadingIndicator(size: TwakeProgressIndicatorSize.large),
    );

    expect(
      tester.getSize(find.byType(TwakeProgressIndicator)),
      const Size.square(32),
    );
  });
}
