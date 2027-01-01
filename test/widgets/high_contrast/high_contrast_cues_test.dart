import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/avatar/round_avatar_style.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/pages/chat/events/call_bubble.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/widgets/avatar/avatar_gradient_placeholder.dart';
import 'package:twake_chat/widgets/avatar/avatar_style.dart';
import 'package:twake_chat/widgets/high_contrast/high_contrast_outline.dart';
import 'package:twake_chat/widgets/layouts/adaptive_layout/floating_navigation_bar.dart';
import 'package:twake_chat/widgets/layouts/enum/adaptive_destinations_enum.dart';
import 'package:twake_chat/widgets/twake_components/filter_pills.dart';
import 'package:twake_chat/widgets/twake_components/floating_capsule.dart';
import 'package:twake_chat/widgets/twake_components/selectable_ink_well.dart';
import 'package:twake_chat/widgets/twake_components/twake_search_bar.dart';

import '../../utils/wcag_contrast.dart';
import 'high_contrast_app.dart';
import 'high_contrast_cues_app.dart';

const _search = TwakeSearchBar(hintText: 'Search', clearTooltip: 'Clear');

Widget _row({required bool isSelected}) =>
    SelectableInkWell(isSelected: isSelected, child: const Text('Row'));

Widget _pill({required bool isSelected}) =>
    FilterPill(label: 'Work', isSelected: isSelected, onTap: () {});

Widget _bubble({required bool isOwn}) => Padding(
  padding: const EdgeInsets.all(8),
  child: CallBubble(
    isOwnMessage: isOwn,
    isAlignedToEnd: isOwn,
    isVideo: false,
    title: 'Call',
    statusIcon: Icons.call,
    status: 'Ended',
    statusColor: Colors.black,
    sentAt: DateTime(2026),
  ),
);

Widget _tabs() => FloatingNavigationBar(
  destinations: const [
    AdaptiveDestinationEnum.contacts,
    AdaptiveDestinationEnum.settings,
  ],
  selected: AdaptiveDestinationEnum.contacts,
  onDestinationSelected: (_) {},
);

void main() {
  setUpAll(HighContrastApp.registerResponsive);

  for (final brightness in Brightness.values) {
    group('in the ${brightness.name} high contrast', () {
      _searchTests(brightness);
      _bubbleTests(brightness);
      _selectionTests(brightness);
      _avatarTest(brightness);
      _largeTextTest(brightness);
    });
    _offTests(brightness);
  }

  testWidgets('a search keeps its text and focus when the mode changes', (
    tester,
  ) async {
    final app = CuesApp(tester);
    const look = CuesLook(Brightness.light, highContrast: false);
    await app.pump(look, _search);
    await tester.enterText(find.byType(TextField), 'nora');
    await app.pump(const CuesLook(Brightness.light), _search);

    expect(find.text('nora'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );
  });
}

void _expectRatio(double least, Color color, Iterable<Color> neighbours) {
  for (final neighbour in neighbours) {
    expect(
      WcagContrast.ratio(color, neighbour),
      greaterThanOrEqualTo(least),
      reason: '$color on $neighbour',
    );
  }
}

BorderSide _outlineOf(WidgetTester tester) => tester
    .widget<HighContrastOutline>(find.byType(HighContrastOutline).first)
    .side;

List<BoxShadow> _shadowsOf(WidgetTester tester) =>
    tester.widget<MessageBubble>(find.byType(MessageBubble)).shadows;

/// The side of the shape that marks the selected tab.
BorderSide _tabSide(WidgetTester tester) {
  final marks = tester
      .widgetList<DecoratedBox>(
        find.descendant(
          of: find.descendant(
            of: find.byType(FloatingCapsule),
            matching: find.byType(Material),
          ),
          matching: find.byType(DecoratedBox),
        ),
      )
      .map((box) => box.decoration)
      .whereType<ShapeDecoration>()
      .map((decoration) => decoration.shape)
      .whereType<StadiumBorder>();
  return marks.first.side;
}

void _searchTests(Brightness brightness) {
  testWidgets('a search field has an edge and a readable hint', (tester) async {
    final app = CuesApp(tester);
    await app.pump(CuesLook(brightness), _search);
    final style = tester
        .widget<LinagoraSearchBar>(find.byType(LinagoraSearchBar))
        .style!;

    _expectRatio(3, _outlineOf(tester).color, [
      style.color,
      app.scheme.surface,
      app.scheme.surfaceContainer,
    ]);
    for (final color in [style.hintColor, style.iconColor, style.textColor]) {
      _expectRatio(4.5, color, [style.color]);
    }
  });
}

void _bubbleTests(Brightness brightness) {
  for (final isOwn in [true, false]) {
    testWidgets('a bubble has an edge, own: $isOwn', (tester) async {
      final app = CuesApp(tester);
      await app.pump(CuesLook(brightness), _bubble(isOwn: isOwn));
      final line = _shadowsOf(tester).single;

      expect(
        (line.spreadRadius, line.blurRadius, line.offset),
        (1, 0, Offset.zero),
      );
      _expectRatio(3, line.color, [
        app.scheme.surface,
        MessageStyle.bubbleColor(app.context, isOwn),
      ]);
    });
  }
}

void _selectionTests(Brightness brightness) {
  testWidgets('a selected row has an outline, the others none', (tester) async {
    final app = CuesApp(tester);
    await app.pump(CuesLook(brightness), _row(isSelected: true));
    final side = _outlineOf(tester);
    expect(side.width, 2);
    _expectRatio(3, side.color, [
      app.scheme.surfaceContainer,
      app.scheme.secondaryContainer,
    ]);

    await app.pump(CuesLook(brightness), _row(isSelected: false));
    expect(_outlineOf(tester), BorderSide.none);
  });

  testWidgets('a selected filter has a check mark, the others an edge', (
    tester,
  ) async {
    final app = CuesApp(tester);
    await app.pump(CuesLook(brightness), _pill(isSelected: true));
    expect(find.byIcon(Icons.check), findsOneWidget);

    await app.pump(CuesLook(brightness), _pill(isSelected: false));
    expect(find.byIcon(Icons.check), findsNothing);
    final shape = app.materialShapeIn(find.byType(FilterPill));
    _expectRatio(3, (shape! as StadiumBorder).side.color, [
      app.scheme.surface,
      app.scheme.surfaceContainer,
    ]);
  });

  testWidgets('the selected tab has an outline, its bar an edge', (
    tester,
  ) async {
    final app = CuesApp(tester);
    await app.pump(CuesLook(brightness), _tabs());
    final bar = app.materialShapeIn(find.byType(FloatingCapsule));

    expect(_tabSide(tester).width, 2);
    _expectRatio(3, _tabSide(tester).color, [
      app.scheme.surface,
      app.scheme.surfaceContainerLowest,
    ]);
    _expectRatio(3, (bar! as StadiumBorder).side.color, [
      app.scheme.surface,
      app.scheme.surfaceContainerLowest,
    ]);
  });
}

void _avatarTest(Brightness brightness) {
  testWidgets('initials read at 4.5:1 on every avatar', (tester) async {
    final app = CuesApp(tester);
    await app.pump(CuesLook(brightness), const SizedBox());
    final color = AvatarStyle.initialsColor(app.context);

    for (final gradient in RoundAvatarStyle.defaultGradientColors) {
      _expectRatio(4.5, color, [
        for (var step = 0; step <= 10; step++)
          Color.lerp(gradient.first, gradient.last, step / 10)!,
      ]);
    }
  });
}

void _largeTextTest(Brightness brightness) {
  testWidgets('nothing overflows with the text twice as large', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await CuesApp(tester).pump(
      CuesLook(brightness, textScale: 2),
      Column(
        children: [
          _search,
          _row(isSelected: true),
          FilterPills(
            semanticsLabel: 'Filters',
            pills: [_pill(isSelected: true), _pill(isSelected: false)],
          ),
          _bubble(isOwn: true),
          _tabs(),
        ],
      ),
    );

    expect(tester.takeException(), isNull);
  });
}

void _offTests(Brightness brightness) {
  final look = CuesLook(brightness, highContrast: false);

  testWidgets('no ${brightness.name} cue is drawn when it is off', (
    tester,
  ) async {
    final app = CuesApp(tester);
    await app.pump(look, _row(isSelected: true));
    expect(_outlineOf(tester), BorderSide.none);

    await app.pump(look, _pill(isSelected: true));
    expect(find.byIcon(Icons.check), findsNothing);
    expect(app.materialShapeIn(find.byType(FilterPill)), const StadiumBorder());

    await app.pump(look, _bubble(isOwn: true));
    expect(_shadowsOf(tester), kBubbleShadow);

    await app.pump(look, _tabs());
    expect(_tabSide(tester), BorderSide.none);
    expect(
      app.materialShapeIn(find.byType(FloatingCapsule)),
      const StadiumBorder(),
    );

    await app.pump(
      look,
      const AvatarGradientPlaceholder(
        name: 'Nora',
        width: 40,
        height: 40,
        fontSize: 16,
      ),
    );
    expect(tester.widget<Text>(find.byType(Text)).style!.color, Colors.white);
  });

  testWidgets('a ${brightness.name} search is that of the design system when '
      'it is off', (tester) async {
    final app = CuesApp(tester);
    await app.pump(look, _search);

    expect(_outlineOf(tester), BorderSide.none);
    expect(
      tester.widget<LinagoraSearchBar>(find.byType(LinagoraSearchBar)).style,
      same(LinagoraSearchBarStyle.of(app.context)),
    );
  });
}
