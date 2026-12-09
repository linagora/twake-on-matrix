import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_appbar.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/floating_capsule.dart';

/// The header of Contacts: the header of every page on a phone (D42), with
/// adding a contact in a capsule; on a wide screen the header of main,
/// unchanged.
Future<void> _pump(WidgetTester tester, {required double width}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final searchMode = ValueNotifier(false);
  addTearDown(searchMode.dispose);
  final focus = FocusNode();
  addTearDown(focus.dispose);
  final text = TextEditingController();
  addTearDown(text.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: ContactsAppBar(
          isSearchModeNotifier: searchMode,
          searchFocusNode: focus,
          textEditingController: text,
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    if (!getIt.isRegistered<ResponsiveUtils>()) {
      getIt.registerSingleton(ResponsiveUtils());
    }
  });

  final addContact = find.byIcon(Icons.person_add_alt);

  testWidgets('on a phone, adding a contact is a dark icon in a capsule', (
    tester,
  ) async {
    await _pump(tester, width: 400);

    expect(
      find.ancestor(of: addContact, matching: find.byType(FloatingCapsule)),
      findsOneWidget,
    );
    expect(find.byTooltip('New contact'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(of: addContact, matching: find.byType(IconButton)),
          )
          .color,
      LinagoraSysColors.material().onSurface,
    );
  });

  testWidgets('on a phone, no divider sits under the search', (tester) async {
    await _pump(tester, width: 400);

    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('on a wide screen, the header is that of main: a bare blue '
      'icon to add a contact and no divider', (tester) async {
    await _pump(tester, width: 1300);

    expect(find.byType(FloatingCapsule), findsNothing);
    expect(
      tester.widget<Icon>(addContact).color,
      Theme.of(tester.element(addContact)).colorScheme.primary,
    );
    expect(find.byType(Divider), findsNothing);
  });
}
