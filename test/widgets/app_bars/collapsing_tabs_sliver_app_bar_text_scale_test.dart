import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/app_bars/collapsing_tabs_sliver_app_bar.dart';

import '../../utils/app_font.dart';
import '../../utils/rendered_text.dart';

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(320, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: appTextTheme(),
      home: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: Scaffold(
          body: DefaultTabController(
            length: 2,
            child: NestedScrollView(
              headerSliverBuilder: (context, innerBoxIsScrolled) => [
                CollapsingTabsSliverAppBar(
                  backgroundColor: Colors.white,
                  headerHeight: 120,
                  tabTitles: const ['Members', 'Shared media'],
                  tabController: null,
                  innerBoxIsScrolled: innerBoxIsScrolled,
                  header: const SizedBox(
                    height: 120,
                    child: Text('header', style: TextStyle(fontSize: 10)),
                  ),
                ),
              ],
              body: const TabBarView(
                children: [Text('page one'), Text('page two')],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppFont);

  group('CollapsingTabsSliverAppBar at a large text size', () {
    testWidgets('whenTextScaleIsTwo_theHeaderTextIsRenderedTwenty', (
      tester,
    ) async {
      await _pump(tester);

      expect(tester.renderedTenUnits(find.text('header')), 20);
    });

    testWidgets('whenTextScaleIsTwo_aTabTitleIsRenderedTwiceItsSize', (
      tester,
    ) async {
      await _pump(tester);

      expect(tester.renderedTenUnits(find.text('Members')), 20);
    });

    testWidgets('whenTextScaleIsTwo_everyTabTitleIsShownInFull', (
      tester,
    ) async {
      await _pump(tester);

      for (final title in ['Members', 'Shared media']) {
        final label = find.text(title);
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        final tabs = tester.getRect(find.byType(TabBar));
        final text = tester.getRect(label);
        expect(tester.isFullyShown(label), isTrue);
        expect(tester.textLines(label), hasLength(1));
        expect(text.left, greaterThanOrEqualTo(tabs.left));
        expect(text.right, lessThanOrEqualTo(tabs.right));
        expect(text.bottom, lessThanOrEqualTo(tabs.bottom));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('whenTextScaleIsTwo_everyTabCanBeReached', (tester) async {
      await _pump(tester);

      await tester.ensureVisible(find.text('Shared media'));
      await tester.tap(find.text('Shared media'));
      await tester.pumpAndSettle();

      expect(find.text('page two'), findsOneWidget);
    });
  });
}
