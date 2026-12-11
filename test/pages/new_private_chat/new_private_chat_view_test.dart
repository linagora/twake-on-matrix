import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/app_state/contact/get_contacts_state.dart';
import 'package:twake_chat/pages/new_private_chat/widget/no_contacts_found.dart';
import 'package:twake_chat/presentation/model/contact/get_presentation_contacts_empty.dart';
import 'package:twake_chat/domain/usecase/contacts/delete_third_party_contact_box_interactor.dart';
import 'package:twake_chat/domain/usecase/contacts/post_address_book_interactor.dart';
import 'package:twake_chat/domain/usecase/invitation/get_invitation_status_interactor.dart';
import 'package:twake_chat/domain/usecase/invitation/hive_delete_invitation_status_interactor.dart';
import 'package:twake_chat/domain/usecase/invitation/hive_get_invitation_status_interactor.dart';
import 'package:twake_chat/domain/usecase/search/search_recent_chat_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/new_private_chat/new_private_chat.dart';
import 'package:twake_chat/pages/new_private_chat/new_private_chat_view.dart';
import 'package:twake_chat/presentation/model/contact/get_presentation_contacts_success.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/contacts/person_list_item.dart';
import 'package:twake_chat/widgets/contacts/people_search_providers.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';

class _FakeClient extends Fake implements Client {
  @override
  String? get userID => '@me:server';
}

class _FakeMatrixState extends Fake implements MatrixState {
  @override
  Client get client => _FakeClient();

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

class _FakeHiveGetInvitationStatusInteractor extends Fake
    implements HiveGetInvitationStatusInteractor {}

class _FakeGetInvitationStatusInteractor extends Fake
    implements GetInvitationStatusInteractor {}

class _FakePostAddressBookInteractor extends Fake
    implements PostAddressBookInteractor {}

class _FakeHiveDeleteInvitationStatusInteractor extends Fake
    implements HiveDeleteInvitationStatusInteractor {}

class _FakeDeleteThirdPartyContactBoxInteractor extends Fake
    implements DeleteThirdPartyContactBoxInteractor {}

void main() {
  final getIt = GetIt.instance;

  setUp(() {
    getIt
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton(SearchRecentChatInteractor())
      ..registerSingleton<HiveGetInvitationStatusInteractor>(
        _FakeHiveGetInvitationStatusInteractor(),
      )
      ..registerSingleton<GetInvitationStatusInteractor>(
        _FakeGetInvitationStatusInteractor(),
      )
      ..registerSingleton<PostAddressBookInteractor>(
        _FakePostAddressBookInteractor(),
      )
      ..registerSingleton<HiveDeleteInvitationStatusInteractor>(
        _FakeHiveDeleteInvitationStatusInteractor(),
      )
      ..registerSingleton<DeleteThirdPartyContactBoxInteractor>(
        _FakeDeleteThirdPartyContactBoxInteractor(),
      );
  });

  tearDown(() => getIt.reset());

  Future<NewPrivateChatScreenState> pumpView(
    WidgetTester tester,
    Either<Failure, Success> contacts, {
    String keyword = '',
  }) async {
    final controller = NewPrivateChatScreenState();
    controller.presentationContactNotifier.value = contacts;
    controller.textEditingController.text = keyword;
    addTearDown(controller.disposeContactsMixin);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          activeUserIdProvider.overrideWithValue('@me:server'),
          recentPeopleProvider.overrideWith((ref) async => const []),
          knownPeopleProvider.overrideWith((ref) async => const []),
          directoryPeopleProvider.overrideWith((ref, term) async => const []),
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
            home: Provider<MatrixState>.value(
              value: _FakeMatrixState(),
              child: NewPrivateChatView(controller),
            ),
          ),
        ),
      ),
    );
    return controller;
  }

  testWidgets('builds only the contact tiles that fit on screen', (
    tester,
  ) async {
    const contactCount = 300;
    await pumpView(
      tester,
      Right(
        GetPresentationContactsSuccess(
          keyword: '',
          contacts: List.generate(
            contactCount,
            (index) => PresentationContact(
              matrixId: '@user$index:server',
              displayName: 'Contact $index',
            ),
          ),
        ),
      ),
      keyword: 'Contact',
    );
    await tester.pump();

    final builtTiles = find
        .byType(PersonListItem, skipOffstage: false)
        .evaluate()
        .length;
    expect(builtTiles, greaterThan(0));
    expect(builtTiles, lessThan(contactCount ~/ 10));
  });

  testWidgets('shows no results when nobody matches', (tester) async {
    await pumpView(
      tester,
      const Left(GetPresentationContactsEmpty(keyword: 'nobody')),
      keyword: 'nobody',
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(NoContactsFound), findsOneWidget);
    expect(find.byType(PersonListItem), findsNothing);
  });

  testWidgets('shows the typed Matrix ID as a person', (tester) async {
    const matrixId = '@typed:server';
    await pumpView(
      tester,
      const Left(GetPresentationContactsEmpty(keyword: matrixId)),
      keyword: matrixId,
    );
    await tester.pump();

    expect(find.byType(PersonListItem), findsOneWidget);
    expect(
      tester.widget<PersonListItem>(find.byType(PersonListItem)).matrixId,
      matrixId,
    );
  });

  testWidgets('offers Saved messages among the new chat actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpView(tester, const Right(ContactsLoading()));

    expect(find.text('Saved messages'), findsOneWidget);
    expect(find.byIcon(Icons.bookmark_outline), findsOneWidget);
  });

  test('openSavedMessages_afterDispose_doesNothing', () {
    final controller = NewPrivateChatScreenState();
    addTearDown(controller.disposeContactsMixin);

    expect(controller.openSavedMessages, returnsNormally);
  });
}
