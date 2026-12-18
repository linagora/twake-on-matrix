import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/chat/sticky_timestamp_widget.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

/// Pumps the timestamp under the real light or dark theme of the app and
/// returns the colour scheme that was pumped.
Future<ColorScheme> _pumpTimestamp(
  WidgetTester tester, {
  required bool isStickyHeader,
  required Brightness brightness,
}) async {
  late ThemeData light;
  late ThemeData dark;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          final themes = TwakeThemes.buildThemes(context);
          light = themes.light;
          dark = themes.dark;
          return const SizedBox();
        },
      ),
    ),
  );
  final theme = brightness == Brightness.light ? light : dark;
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Scaffold(
        body: StickyTimestampWidget(
          content: 'Today',
          isStickyHeader: isStickyHeader,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle(); // the theme change is animated
  return theme.colorScheme;
}

double _pillOpacity(WidgetTester tester) => tester
    .widget<Opacity>(
      find.ancestor(of: find.text('Today'), matching: find.byType(Opacity)),
    )
    .opacity;

Color _textColor(WidgetTester tester) =>
    tester.widget<Text>(find.text('Today')).style!.color!;

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  group('StickyTimestampWidget', () {
    for (final brightness in Brightness.values) {
      testWidgets(
        'a sticky header fades the whole pill to 0.8 opacity (${brightness.name})',
        (tester) async {
          final scheme = await _pumpTimestamp(
            tester,
            isStickyHeader: true,
            brightness: brightness,
          );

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
          expect(decoration.color, scheme.surfaceContainerLowest);
          expect(_textColor(tester), scheme.onSurfaceVariant);
        },
      );

      testWidgets(
        'an inline timestamp stays fully opaque (${brightness.name})',
        (tester) async {
          final scheme = await _pumpTimestamp(
            tester,
            isStickyHeader: false,
            brightness: brightness,
          );

          expect(_pillOpacity(tester), 1.0);
          expect(_textColor(tester), scheme.onSurfaceVariant);
        },
      );
    }
  });
}
