import 'package:twake_chat/pages/new_private_chat/widget/contact_status_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:twake_chat/domain/model/contact/contact_status.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';

/// Pumps the widget under the app themes, in the given mode.
Future<void> _pump(
  WidgetTester tester,
  ContactStatus status,
  ThemeMode mode,
) async {
  late ({ThemeData light, ThemeData dark}) themes;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          themes = TwakeThemes.buildThemes(context);
          return const SizedBox();
        },
      ),
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: themes.light,
      darkTheme: themes.dark,
      themeMode: mode,
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(body: ContactStatusWidget(status: status)),
    ),
  );
  // The theme change of the same MaterialApp is animated.
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  group('ContactStatusWidget', () {
    for (final (name, mode, tokens) in [
      ('light', ThemeMode.light, TwakeUiColors.light),
      ('dark', ThemeMode.dark, TwakeUiColors.dark),
    ]) {
      testWidgets('renders correctly for inactive status in the $name theme', (
        WidgetTester tester,
      ) async {
        await _pump(tester, ContactStatus.inactive, mode);

        expect(find.byType(SvgPicture), findsOneWidget);

        expect(find.byType(Text), findsOneWidget);

        final svgPicture = tester.widget<SvgPicture>(find.byType(SvgPicture));
        expect(
          svgPicture.colorFilter,
          ColorFilter.mode(tokens.text.disabled, BlendMode.srcIn),
        );

        final text = tester.widget<Text>(find.byType(Text));
        expect(text.style?.color, tokens.text.disabled);
        expect(
          text.style?.fontSize,
          Theme.of(
            tester.element(find.byType(ContactStatusWidget)),
          ).textTheme.bodySmall?.fontSize,
        );
      });
    }

    testWidgets('renders correctly for active status', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: ContactStatusWidget(status: ContactStatus.active),
          ),
        ),
      );

      expect(find.byType(SvgPicture), findsNothing);
      expect(find.byType(Text), findsNothing);
      expect(find.byType(SizedBox), findsOneWidget);
    });
  });
}
