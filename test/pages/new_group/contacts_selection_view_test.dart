import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, UncontrolledProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:provider/provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/domain/usecase/search/search_recent_chat_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:dartz/dartz.dart' hide State;
import 'package:twake_chat/pages/new_group/contacts_selection.dart';
import 'package:twake_chat/pages/new_group/new_group.dart';
import 'package:twake_chat/pages/new_group/states/new_group_kind.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact_success.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/contacts/people_search_sliver.dart';
import 'package:twake_chat/widgets/contacts/person_list_item.dart';
import 'package:twake_chat/widgets/matrix.dart';

import 'contacts_selection_view_test.mocks.dart';

class _FakeMatrix extends Fake implements MatrixState {
  _FakeMatrix(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrix';
}

@GenerateNiceMocks([MockSpec<Client>(), MockSpec<SearchRecentChatInteractor>()])
void main() {
  setUpAll(() {
    GetIt.instance
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton<SearchRecentChatInteractor>(
        MockSearchRecentChatInteractor(),
      );
  });

  tearDownAll(() => GetIt.instance.reset());

  Future<void> pumpNewGroup(
    WidgetTester tester, {
    required NewGroupKind kind,
    String? parentSpaceId,
  }) async {
    final client = MockClient();
    final matrix = _FakeMatrix(client);
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        matrixClientProvider.overrideWithValue(client),
        activeUserIdProvider.overrideWithValue('@me:server'),
        activeMatrixClientProvider.overrideWithValue(null),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Provider<MatrixState>.value(
          value: matrix,
          child: MaterialApp(
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: NewGroup(kind: kind, parentSpaceId: parentSpaceId),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  bool isSubmitEnabled(WidgetTester tester) =>
      tester.widget<LinagoraButton>(find.byType(LinagoraButton)).onPressed !=
      null;

  group('ContactsSelectionView Next button without anybody selected', () {
    testWidgets('whenPlainGroup_isDisabled', (tester) async {
      await pumpNewGroup(tester, kind: NewGroupKind.group);

      expect(isSubmitEnabled(tester), isFalse);
    });

    testWidgets('whenFeed_isDisabled', (tester) async {
      await pumpNewGroup(tester, kind: NewGroupKind.feed);

      expect(isSubmitEnabled(tester), isFalse);
    });

    testWidgets('whenSpace_isEnabled', (tester) async {
      await pumpNewGroup(tester, kind: NewGroupKind.space);

      expect(isSubmitEnabled(tester), isTrue);
    });

    testWidgets('whenGroupInASpace_isEnabled', (tester) async {
      await pumpNewGroup(
        tester,
        kind: NewGroupKind.group,
        parentSpaceId: '!space',
      );

      expect(isSubmitEnabled(tester), isTrue);
    });
  });

  group('ContactsSelectionView phone contacts', () {
    setUp(() => PlatformInfos.isTestingForIOS = true);
    tearDown(() => PlatformInfos.isTestingForIOS = false);

    Future<ContactsSelectionController> showSasha(WidgetTester tester) async {
      await pumpNewGroup(tester, kind: NewGroupKind.group);
      final controller = tester.state<ContactsSelectionController>(
        find.byType(NewGroup),
      );
      controller.presentationPhonebookContactNotifier.value = const Right(
        PresentationContactsSuccess(
          contacts: [
            PresentationContact(
              matrixId: '@sasha:server',
              displayName: 'Sasha',
            ),
          ],
          keyword: '',
        ),
      );
      await tester.pump();
      return controller;
    }

    PersonPickerRow sashaRow(WidgetTester tester) => tester.widget(
      find.ancestor(
        of: find.text('Sasha'),
        matching: find.byType(PersonPickerRow),
      ),
    );

    testWidgets('whenListed_useTheRowOfRecentChats', (tester) async {
      await showSasha(tester);

      expect(find.byType(Checkbox), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is PersonListItem && widget.matrixId == '@sasha:server',
        ),
        findsOneWidget,
      );
    });

    testWidgets('whenListed_showUnderTheirOwnHeader', (tester) async {
      await showSasha(tester);

      expect(find.widgetWithText(PeopleSectionHeader, 'Contacts'), findsOne);
    });

    testWidgets('whenTapped_isSelected', (tester) async {
      final controller = await showSasha(tester);

      await tester.tap(find.text('Sasha'));
      await tester.pump();

      expect(
        controller.selectedContactsMapNotifier.contactsList.map(
          (c) => c.matrixId,
        ),
        ['@sasha:server'],
      );
      expect(sashaRow(tester).selected, isTrue);
      expect(isSubmitEnabled(tester), isTrue);
    });
  });
}
