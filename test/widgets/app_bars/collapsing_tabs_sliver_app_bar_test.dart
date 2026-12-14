import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/widgets/app_bars/collapsing_tabs_sliver_app_bar.dart';

import '../../utils/rendered_text.dart';

class _InfoScreen {
  _InfoScreen(this.tester);

  static const double headerHeight = 200;
  static const double statusBarHeight = 40;

  final WidgetTester tester;

  Rect get screenAppBar => tester.getRect(find.widgetWithText(AppBar, 'Info'));

  Rect get header => tester.getRect(find.text('header'));

  Rect get tabs => tester.getRect(find.byType(TabBar));

  Future<void> pump({List<String> tabTitles = const ['One', 'Two']}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: statusBarHeight);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('Info')),
          body: DefaultTabController(
            length: tabTitles.length,
            child: NestedScrollView(
              physics: const ClampingScrollPhysics(),
              headerSliverBuilder: (context, innerBoxIsScrolled) => [
                SliverOverlapAbsorber(
                  handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                    context,
                  ),
                  sliver: CollapsingTabsSliverAppBar(
                    backgroundColor: Colors.white,
                    headerHeight: headerHeight,
                    tabTitles: tabTitles,
                    tabController: null,
                    innerBoxIsScrolled: innerBoxIsScrolled,
                    header: const SizedBox(
                      height: headerHeight,
                      child: Text('header'),
                    ),
                  ),
                ),
              ],
              body: ListView.builder(
                padding: const EdgeInsets.only(top: 50),
                itemCount: 100,
                itemBuilder: (_, index) =>
                    SizedBox(height: 60, child: Text('item $index')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> collapse() async {
    await tester.dragFrom(const Offset(400, 500), const Offset(0, -400));
    await tester.pumpAndSettle();
  }
}

void main() {
  group('CollapsingTabsSliverAppBar under a screen app bar', () {
    testWidgets('the header starts below the app bar and the status bar', (
      tester,
    ) async {
      final screen = _InfoScreen(tester);

      await screen.pump();

      expect(
        screen.screenAppBar.bottom,
        _InfoScreen.statusBarHeight + kToolbarHeight,
      );
      expect(screen.header.top, screen.screenAppBar.bottom);
      expect(screen.tabs.top, screen.header.top + _InfoScreen.headerHeight);
    });

    testWidgets('the collapsed tabs stay right below the app bar', (
      tester,
    ) async {
      final screen = _InfoScreen(tester);
      await screen.pump();

      await screen.collapse();

      expect(screen.tabs.top, screen.screenAppBar.bottom);
    });
  });

  group('CollapsingTabsSliverAppBar tabs', () {
    testWidgets('five tab titles are shown in full on a phone', (tester) async {
      const titles = ['Members', 'Media', 'Links', 'Files', 'Meetings'];
      tester.view.physicalSize = const Size(390, 844);
      final screen = _InfoScreen(tester);
      await screen.pump(tabTitles: titles);

      for (final title in titles) {
        final label = find.text(title);
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        final text = tester.getRect(label);
        expect(tester.isFullyShown(label), isTrue);
        expect(text.left, greaterThanOrEqualTo(screen.tabs.left));
        expect(text.right, lessThanOrEqualTo(screen.tabs.right));
      }
    });
  });
}
