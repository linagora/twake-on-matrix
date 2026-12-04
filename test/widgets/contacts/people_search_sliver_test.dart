import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/people_search/entities/person.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';
import 'package:twake_chat/pages/new_private_chat/widget/no_contacts_found.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/widgets/contacts/people_search_providers.dart';
import 'package:twake_chat/widgets/contacts/people_search_sliver.dart';
import 'package:twake_chat/widgets/contacts/person_list_item.dart';
import 'package:twake_chat/widgets/twake_components/twake_loading/twake_progress_indicator.dart';

const _me = '@me:server';

void main() {
  setUpAll(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDownAll(() => GetIt.instance.reset());

  Future<void> pumpSliver(
    WidgetTester tester, {
    required String keyword,
    List<Person> recents = const [],
    List<Person> known = const [],
    Future<List<Person>> Function(String term)? directory,
  }) async {
    final controller = TextEditingController(text: keyword);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          activeUserIdProvider.overrideWithValue(_me),
          recentPeopleProvider.overrideWith((ref) async => recents),
          knownPeopleProvider.overrideWith((ref) async => known),
          directoryPeopleProvider.overrideWith(
            (ref, term) => directory?.call(term) ?? Future.value(const []),
          ),
          hasDirectChatProvider.overrideWith((ref, matrixId) async => false),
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
              body: CustomScrollView(
                slivers: [
                  PeopleSearchSliver(
                    textEditingController: controller,
                    onTap: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Iterable<String> listedIds(WidgetTester tester) => tester
      .widgetList<PersonListItem>(find.byType(PersonListItem))
      .map((item) => item.matrixId);

  group('PeopleSearchSliver directory search', () {
    testWidgets('whileLoading_showsALoaderNotNoResults', (tester) async {
      final pending = Completer<List<Person>>();
      await pumpSliver(
        tester,
        keyword: 'emma',
        directory: (_) => pending.future,
      );

      expect(find.byType(TwakeProgressIndicator), findsOneWidget);
      expect(find.text('On this server'), findsOneWidget);
      expect(find.byType(NoContactsFound), findsNothing);
    });

    testWidgets('onError_saysTheSearchFailed', (tester) async {
      await pumpSliver(
        tester,
        keyword: 'emma',
        directory: (_) => Future.error(Exception('boom')),
      );
      await tester.pump();

      expect(find.text("Couldn't search the server"), findsOneWidget);
      expect(find.byType(NoContactsFound), findsNothing);
      expect(find.byType(TwakeProgressIndicator), findsNothing);
    });

    testWidgets('withResults_listsThemUnderOnThisServer', (tester) async {
      await pumpSliver(
        tester,
        keyword: 'emma',
        directory: (_) async => const [
          Person(matrixId: '@emma:server', displayName: 'Emma'),
        ],
      );
      await tester.pump();

      expect(find.text('On this server'), findsOneWidget);
      expect(listedIds(tester), ['@emma:server']);
      expect(find.byType(TwakeProgressIndicator), findsNothing);
    });

    testWidgets('withNoMatchAnywhere_showsNoResults', (tester) async {
      await pumpSliver(tester, keyword: 'zzz');
      await tester.pump();

      expect(find.byType(NoContactsFound), findsOneWidget);
    });
  });

  group('PeopleSearchSliver own user', () {
    testWidgets('typedOwnMatrixId_isNotListed', (tester) async {
      await pumpSliver(tester, keyword: _me);
      await tester.pump();

      expect(listedIds(tester), isEmpty);
    });

    testWidgets('ownEntryInKnownPeople_isNotListed', (tester) async {
      await pumpSliver(
        tester,
        keyword: 'me',
        known: const [
          Person(matrixId: _me, displayName: 'Me'),
          Person(matrixId: '@mel:server', displayName: 'Mel'),
        ],
        directory: (_) async => const [Person(matrixId: _me)],
      );
      await tester.pump();

      expect(listedIds(tester), ['@mel:server']);
    });

    testWidgets('ownEntryInRecents_isNotListed', (tester) async {
      await pumpSliver(
        tester,
        keyword: '',
        recents: const [
          Person(matrixId: _me),
          Person(matrixId: '@ann:server'),
        ],
      );
      await tester.pump();

      expect(listedIds(tester), ['@ann:server']);
    });
  });
}
