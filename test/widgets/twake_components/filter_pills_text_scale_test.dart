import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/twake_components/filter_pills.dart';

import '../../utils/rendered_text.dart';

const _longLabel = 'Quarterly planning and budget review';

Future<void> _pump(
  WidgetTester tester, {
  double textScale = 2,
  List<String> labels = const ['All', 'Unread', _longLabel, 'Last one'],
  String? selected = 'Unread',
  void Function(String label)? onTap,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: FilterPills(
            semanticsLabel: 'Filters',
            pills: [
              for (final label in labels)
                FilterPill(
                  label: label,
                  isSelected: label == selected,
                  onTap: () => onTap?.call(label),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('FilterPills at a large text size', () {
    testWidgets('whenTextScaleIsTwo_aTenUnitLabelIsRenderedTwenty', (
      tester,
    ) async {
      await _pump(tester);

      expect(tester.renderedTenUnits(find.text('Unread')), 20);
    });

    testWidgets('whenTextScaleIsTwo_theFullLabelIsShown', (tester) async {
      await _pump(tester, labels: const ['Unread', _longLabel]);
      await tester.ensureVisible(find.text(_longLabel));
      await tester.pump();

      expect(tester.isFullyShown(find.text('Unread')), isTrue);
      expect(tester.isFullyShown(find.text(_longLabel)), isTrue);
    });

    testWidgets('whenTextScaleIsTwo_theLabelStaysInsideItsPill', (
      tester,
    ) async {
      await _pump(tester, labels: const ['Unread']);

      final pill = tester.getRect(
        find.descendant(
          of: find.byType(FilterPill),
          matching: find.byType(Material),
        ),
      );
      final text = tester.getRect(find.text('Unread'));
      expect(pill.height, greaterThanOrEqualTo(text.height));
      expect(pill.width, greaterThanOrEqualTo(text.width));
    });

    testWidgets('whenTextScaleIsTwo_everyPillCanBeReachedAndTapped', (
      tester,
    ) async {
      final tapped = <String>[];
      await _pump(tester, onTap: tapped.add);

      for (final label in ['All', 'Unread', _longLabel, 'Last one']) {
        await tester.ensureVisible(find.text(label));
        await tester.pump();
        await tester.tap(find.text(label));
      }

      expect(tapped, ['All', 'Unread', _longLabel, 'Last one']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('whenTextScaleIsTwo_theSelectedPillStillSaysSo', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester);

      expect(
        tester.getSemantics(find.byType(FilterPill).at(1)),
        containsSemantics(isButton: true, isSelected: true),
      );
      expect(
        tester.getSemantics(find.byType(FilterPill).at(0)),
        isNot(containsSemantics(isSelected: true)),
      );
      semantics.dispose();
    });

    testWidgets('whenTextScaleIsTwo_everyPillKeepsAFortyEightPointTarget', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester);

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      for (var i = 0; i < 2; i++) {
        final hit = tester.getRect(
          find
              .descendant(
                of: find.byType(FilterPill).at(i),
                matching: find.byType(GestureDetector),
              )
              .first,
        );
        expect(hit.height, greaterThanOrEqualTo(48));
      }
      semantics.dispose();
    });

    testWidgets('whenTextScaleIsOne_theLabelIsRenderedAtItsOwnSize', (
      tester,
    ) async {
      await _pump(tester, textScale: 1);

      expect(tester.renderedTenUnits(find.text('Unread')), 10);
    });
  });
}
