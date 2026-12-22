import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat_details/chat_details_page_view/chat_details_page_enum.dart';

import '../../utils/app_font.dart';
import '../../utils/avatar_initials.dart';
import '../../utils/rendered_text.dart';
import 'pump_chat_details.dart';

const _tabs = [
  ChatDetailsPage.members,
  ChatDetailsPage.media,
  ChatDetailsPage.links,
  ChatDetailsPage.files,
];
const _tabTitles = ['Members', 'Media', 'Links', 'Files'];
const _actions = ['Message', 'Mute', 'Search', 'Share'];

enum _Name {
  short('Capture room'),
  long('Quarterly planning and budget review');

  const _Name(this.text);

  final String text;
}

const _members = '3 members';

Future<void> _pump(
  WidgetTester tester,
  (double, double) screen, {
  _Name name = _Name.short,
}) async {
  tester.view.physicalSize = Size(screen.$1, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = screen.$2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpDetails(
    tester,
    group: FakeGroup(name: name.text, joinedMembers: 3),
    screen: DetailsScreen(tabs: _tabs, onAction: () {}, theme: appTextTheme()),
  );
}

Rect _button(WidgetTester tester, Finder label) => tester.getRect(
  find.ancestor(of: label, matching: find.byType(InkWell)).first,
);

extension on (double, double) {
  String get at => 'at ${$1} dp, text scale ${$2}';
}

void _initialsAndTabsTests((double, double) screen) {
  testWidgets('the group initials stay inside their circle ${screen.at}', (
    tester,
  ) async {
    await _pump(tester, screen);
    tester.takeException();

    tester.expectInitialsInsideAvatar(find.text('CR'));
  });

  testWidgets('each tab is one line, readable in full ${screen.at}', (
    tester,
  ) async {
    await _pump(tester, screen);
    tester.takeException();

    for (final title in _tabTitles) {
      final label = find.text(title);
      await tester.ensureVisible(label);
      await tester.pumpAndSettle();
      final text = tester.getRect(label);
      final bar = tester.getRect(find.byType(TabBar));

      expect(tester.textLines(label), hasLength(1), reason: title);
      expect(tester.isFullyShown(label), isTrue, reason: title);
      expect(text.left, greaterThanOrEqualTo(0), reason: title);
      expect(text.right, lessThanOrEqualTo(screen.$1), reason: title);
      expect(text.bottom, lessThanOrEqualTo(bar.bottom), reason: title);
    }
  });
}

void _actionTests((double, double) screen) {
  testWidgets('no action label is broken or clipped ${screen.at}', (
    tester,
  ) async {
    await _pump(tester, screen);
    tester.takeException();

    for (final action in _actions) {
      final label = find.text(action);
      final text = tester.getRect(label);
      final button = _button(tester, label);

      expect(tester.keepsWordsWhole(label), isTrue, reason: action);
      expect(tester.isFullyShown(label), isTrue, reason: action);
      expect(text.left, greaterThanOrEqualTo(button.left), reason: action);
      expect(text.right, lessThanOrEqualTo(button.right), reason: action);
      expect(text.bottom, lessThanOrEqualTo(button.bottom), reason: action);
    }
  });

  testWidgets('the four action buttons have the same height ${screen.at}', (
    tester,
  ) async {
    await _pump(tester, screen);
    tester.takeException();

    expect({
      for (final a in _actions) _button(tester, find.text(a)).height.round(),
    }, hasLength(1));
  });
}

void _scrollTest((double, double) screen) {
  testWidgets('at no scroll offset do the tabs cover the header ${screen.at}', (
    tester,
  ) async {
    await _pump(tester, screen);
    tester.takeException();
    final outer = tester.state<ScrollableState>(find.byType(Scrollable).first);
    final covered = <String>{};

    for (var offset = 0.0; ; offset += 40) {
      final position = outer.position;
      position.jumpTo(offset.clamp(0, position.maxScrollExtent));
      await tester.pump();
      final bar = tester.getRect(find.byType(TabBar));
      for (final content in [..._actions, 'Description', 'No description']) {
        final found = find.text(content);
        if (found.evaluate().isEmpty) continue;
        final text = tester.getRect(found);
        if (text.bottom > 0 && text.bottom > bar.top + 0.5) {
          covered.add(content);
        }
      }
      if (offset >= position.maxScrollExtent) break;
    }

    expect(covered, isEmpty);
  });
}

void _nameTests((double, double) screen) {
  for (final name in _Name.values) {
    testWidgets(
      'the name "${name.text}" wraps between words and is centred like the '
      'member count ${screen.at}',
      (tester) async {
        await _pump(tester, screen, name: name);
        tester.takeException();

        expect(tester.keepsWordsWhole(find.text(name.text)), isTrue);
        for (final line in [
          ...tester.textLines(find.text(name.text)),
          ...tester.textLines(find.text(_members)),
        ]) {
          expect(line.center.dx, moreOrLessEquals(screen.$1 / 2, epsilon: 2));
        }
      },
    );
  }

  testWidgets('the header height fits its content ${screen.at}', (
    tester,
  ) async {
    await _pump(tester, screen);

    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.text('No description')).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(TabBar)).top),
    );
  });
}

void main() {
  setUpAll(loadAppFont);

  for (final screen in largeTextScreens) {
    _initialsAndTabsTests(screen);
    _actionTests(screen);
    _scrollTest(screen);
    _nameTests(screen);
  }

  for (final width in [402.0, 360.0]) {
    testWidgets('at $width dp, text scale 1, the four one-line tabs share the '
        'width equally', (tester) async {
      await _pump(tester, (width, 1));

      for (final (i, title) in _tabTitles.indexed) {
        expect(tester.textLines(find.text(title)), hasLength(1), reason: title);
        expect(
          tester.getCenter(find.text(title)).dx,
          moreOrLessEquals(width * (2 * i + 1) / 8, epsilon: 1),
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
}
