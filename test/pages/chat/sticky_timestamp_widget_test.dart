import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/colors/linagora_ref_colors.dart';
import 'package:twake_chat/pages/chat/sticky_timestamp_widget.dart';

Future<void> _pumpTimestamp(
  WidgetTester tester, {
  required bool isStickyHeader,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StickyTimestampWidget(
          content: 'Today',
          isStickyHeader: isStickyHeader,
        ),
      ),
    ),
  );
}

double _pillOpacity(WidgetTester tester) => tester
    .widget<Opacity>(
      find.ancestor(of: find.text('Today'), matching: find.byType(Opacity)),
    )
    .opacity;

Color _textColor(WidgetTester tester) =>
    tester.widget<Text>(find.text('Today')).style!.color!;

void main() {
  final refColors = LinagoraRefColors.material();

  group('StickyTimestampWidget', () {
    testWidgets('a sticky header fades the whole pill to 0.8 opacity', (
      tester,
    ) async {
      await _pumpTimestamp(tester, isStickyHeader: true);

      expect(_pillOpacity(tester), 0.8);
      final decoration =
          tester
                  .widget<Container>(
                    find.ancestor(
                      of: find.text('Today'),
                      matching: find.byType(Container),
                    ),
                  )
                  .decoration!
              as BoxDecoration;
      expect(decoration.color, refColors.primary[100]);
      expect(_textColor(tester), refColors.tertiary[20]);
    });

    testWidgets('an inline timestamp stays fully opaque', (tester) async {
      await _pumpTimestamp(tester, isStickyHeader: false);

      expect(_pillOpacity(tester), 1.0);
      expect(_textColor(tester), refColors.tertiary[20]);
    });
  });
}
