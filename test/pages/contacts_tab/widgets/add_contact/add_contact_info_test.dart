import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/contacts_tab/widgets/add_contact/widgets/add_contact_info.dart';

import '../../../../utils/app_theme.dart';

void main() {
  Future<ThemeData> pump(
    WidgetTester tester,
    Brightness brightness, {
    bool autoFocus = false,
    String? errorMessage,
  }) async {
    final theme = await appThemeOf(tester, brightness);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: AddContactInfo(
            title: 'First name',
            iconData: Icons.person_outline,
            onChanged: (_) {},
            autoFocus: autoFocus,
            errorMessage: errorMessage,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return theme;
  }

  Color? fillOf(WidgetTester tester) {
    final decoration = tester
        .widget<InputDecorator>(find.byType(InputDecorator))
        .decoration;
    return decoration.filled == true
        ? decoration.fillColor
        : Colors.transparent;
  }

  testWidgets('dark theme paints no background behind the input', (
    tester,
  ) async {
    await pump(tester, Brightness.dark);

    expect(fillOf(tester), Colors.transparent);
    expect(find.text('First name'), findsOneWidget);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
  });

  testWidgets('dark theme paints no background when focused', (tester) async {
    await pump(tester, Brightness.dark, autoFocus: true);

    expect(
      tester.widget<InputDecorator>(find.byType(InputDecorator)).isFocused,
      isTrue,
    );
    expect(fillOf(tester), Colors.transparent);
  });

  testWidgets('dark theme paints no background when the input is in error', (
    tester,
  ) async {
    await pump(tester, Brightness.dark, errorMessage: 'Invalid');

    expect(find.text('Invalid'), findsOneWidget);
    expect(fillOf(tester), Colors.transparent);
  });

  testWidgets('light theme keeps the theme input background', (tester) async {
    final theme = await pump(tester, Brightness.light);

    expect(fillOf(tester), theme.inputDecorationTheme.fillColor);
  });
}
