import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';
import 'package:twake_chat/pages/new_group/selected_contacts_map_change_notifier.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/widgets/contacts/selected_people_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_chip.dart';

const _ann = PresentationContact(matrixId: '@ann:server', displayName: 'Ann');
const _bob = PresentationContact(matrixId: '@bob:server', displayName: 'Bob');

void main() {
  setUpAll(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDownAll(() => GetIt.instance.reset());

  Future<SelectedContactsMapChangeNotifier> pumpBar(
    WidgetTester tester,
    List<PresentationContact> picked,
  ) async {
    final selection = SelectedContactsMapChangeNotifier();
    addTearDown(selection.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          contactDisplayProvider.overrideWith(
            (ref, matrixId) async => UnifiedContact(matrixId: matrixId),
          ),
          contactAvatarProvider.overrideWith((ref, matrixId) => null),
        ],
        child: Builder(
          builder: (context) => MaterialApp(
            theme: TwakeThemes.buildTheme(context, Brightness.light),
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  for (final contact in picked) {
                    if (!selection.contactsList.contains(contact)) {
                      selection.onContactTileTap(context, contact);
                    }
                  }
                  return SelectedPeopleBar(selection: selection);
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return selection;
  }

  testWidgets('showsAChipPerPersonAndTheCount', (tester) async {
    await pumpBar(tester, [_ann, _bob]);

    expect(find.byType(TwakeChip), findsNWidgets(2));
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.text('Clear all selected'), findsOneWidget);
  });

  testWidgets('removingTheLastChip_clearsTheSelection', (tester) async {
    final selection = await pumpBar(tester, [_ann]);

    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();

    expect(selection.contactsList, isEmpty);
    expect(selection.haveSelectedContactsNotifier.value, isFalse);
    expect(find.byType(TwakeChip), findsNothing);
  });

  testWidgets('removingOneOfTwoChips_keepsTheOther', (tester) async {
    final selection = await pumpBar(tester, [_ann, _bob]);

    await tester.tap(find.byTooltip('Remove').first);
    await tester.pumpAndSettle();

    expect(selection.contactsList, {_bob});
    expect(selection.haveSelectedContactsNotifier.value, isTrue);
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('clearAll_emptiesTheSelection', (tester) async {
    final selection = await pumpBar(tester, [_ann, _bob]);

    await tester.tap(find.text('Clear all selected'));
    await tester.pumpAndSettle();

    expect(selection.contactsList, isEmpty);
    expect(selection.haveSelectedContactsNotifier.value, isFalse);
    expect(find.byType(TwakeChip), findsNothing);
  });
}
