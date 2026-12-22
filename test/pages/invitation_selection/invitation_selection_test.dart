import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, UncontrolledProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/app_state/room/invite_user_state.dart';
import 'package:twake_chat/domain/exception/room/invite_user_exception.dart';
import 'package:twake_chat/domain/usecase/room/unban_and_invite_users_interactor.dart';
import 'package:twake_chat/domain/usecase/search/search_recent_chat_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/invitation_selection/invitation_selection.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact.dart';
import 'package:twake_chat/presentation/model/contact/presentation_contact_success.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/contacts/people_search_sliver.dart';
import 'package:twake_chat/widgets/matrix.dart';

import 'invitation_selection_test.mocks.dart';

class _FakeMatrix extends Fake implements MatrixState {
  _FakeMatrix(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrix';
}

class _SlowInviteInteractor extends Fake
    implements UnbanAndInviteUsersInteractor {
  final result = StreamController<Either<Failure, Success>>();
  List<String>? invitedUserIds;

  @override
  Stream<Either<Failure, Success>> execute({
    required Room room,
    required List<String> userIds,
  }) {
    invitedUserIds = userIds;
    result.add(Right(InviteUserLoading()));
    return result.stream;
  }
}

const _roomId = '!group:hs1.localhost';
const _remoteUser = '@bob:hs2.localhost';

@GenerateNiceMocks([MockSpec<Client>(), MockSpec<SearchRecentChatInteractor>()])
void main() {
  late _SlowInviteInteractor interactor;

  setUp(() {
    interactor = _SlowInviteInteractor();
    GetIt.instance
      ..registerSingleton(ResponsiveUtils())
      ..registerSingleton<SearchRecentChatInteractor>(
        MockSearchRecentChatInteractor(),
      )
      ..registerSingleton<UnbanAndInviteUsersInteractor>(interactor);
  });

  tearDown(() => GetIt.instance.reset());

  Future<void> openInvitation(
    WidgetTester tester, {
    void Function(Room room)? setUpRoom,
    void Function(MockClient client)? setUpClient,
  }) async {
    final client = MockClient();
    when(client.onRoomState).thenReturn(CachedStreamController());
    setUpClient?.call(client);
    final room = Room(id: _roomId, client: client);
    setUpRoom?.call(room);
    when(client.getRoomById(_roomId)).thenReturn(room);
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
          value: _FakeMatrix(client),
          child: MaterialApp(
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          const InvitationSelection(roomId: _roomId),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> openInvitationAndSubmit(WidgetTester tester) async {
    await openInvitation(tester);

    final controller = tester.state<InvitationSelectionController>(
      find.byType(InvitationSelection),
    );
    controller.selectedContactsMapNotifier.onContactTileTap(
      tester.element(find.byType(InvitationSelection)),
      const PresentationContact(matrixId: _remoteUser),
    );
    controller.onSubmit();
    await tester.pumpAndSettle();
  }

  group('InvitationSelection with a slow federated invite', () {
    testWidgets('whilePending_closesTheScreenAndSendsTheInvite', (
      tester,
    ) async {
      await openInvitationAndSubmit(tester);

      expect(interactor.invitedUserIds, [_remoteUser]);
      expect(find.byType(InvitationSelection), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('whenItSucceeds_showsTheInvitedSnackBar', (tester) async {
      await openInvitationAndSubmit(tester);

      interactor.result.add(const Right(InviteUserSuccess(roomId: _roomId)));
      await tester.pumpAndSettle();

      expect(find.text('Invitation sent'), findsOneWidget);
    });

    testWidgets('whenItFails_showsTheFailureDialog', (tester) async {
      await openInvitationAndSubmit(tester);

      interactor.result.add(
        Left(
          InviteUserSomeFailed(
            inviteUserPartialFailureException:
                InviteUserPartialFailureException(
                  failedUsers: const {
                    _remoteUser: GenericInviteException(userId: _remoteUser),
                  },
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Couldn’t add 1 person to the chat. Try again.'),
        findsOneWidget,
      );
    });

    testWidgets('whenBannedAndOtherInvitesFail_showsBothCounts', (
      tester,
    ) async {
      await openInvitationAndSubmit(tester);

      interactor.result.add(
        Left(
          InviteUserSomeFailed(
            inviteUserPartialFailureException:
                InviteUserPartialFailureException(
                  failedUsers: const {
                    '@banned:server': UserBannedException(
                      userId: '@banned:server',
                    ),
                    _remoteUser: GenericInviteException(userId: _remoteUser),
                  },
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Couldn’t add 2 people. 1 banned, 1 failed for other reasons.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('whenItThrows_showsAnErrorSnackBar', (tester) async {
      await openInvitationAndSubmit(tester);

      interactor.result.addError(Exception('unban failed'));
      await tester.pumpAndSettle();

      expect(find.text('Oops, something went wrong…'), findsOneWidget);
    });

    testWidgets('whenTheHostIsGone_aResultIsIgnored', (tester) async {
      await openInvitationAndSubmit(tester);
      await tester.pumpWidget(const SizedBox());

      interactor.result.add(
        Left(
          InviteUserSomeFailed(
            inviteUserPartialFailureException:
                InviteUserPartialFailureException(
                  failedUsers: const {
                    _remoteUser: GenericInviteException(userId: _remoteUser),
                  },
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('whenTheHostIsGone_anErrorIsIgnored', (tester) async {
      await openInvitationAndSubmit(tester);
      await tester.pumpWidget(const SizedBox());

      interactor.result.addError(Exception('unban failed'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('InvitationSelection phone contacts', () {
    const banned = '@banned:server';
    const member = '@member:server';

    setUp(() => PlatformInfos.isTestingForIOS = true);
    tearDown(() => PlatformInfos.isTestingForIOS = false);

    void addMember(Room room, String userId, String membership) {
      (room.states[EventTypes.RoomMember] ??= {})[userId] = Event(
        type: EventTypes.RoomMember,
        content: {'membership': membership},
        stateKey: userId,
        senderId: '@admin:server',
        eventId: '\$$userId',
        originServerTs: DateTime(2026),
        room: room,
      );
    }

    late Room shownRoom;

    Future<InvitationSelectionController> showPhoneContact(
      WidgetTester tester,
      String matrixId,
    ) async {
      await openInvitation(
        tester,
        setUpRoom: (room) {
          shownRoom = room;
          room.membership = Membership.invite;
          addMember(room, banned, 'ban');
          addMember(room, member, 'join');
        },
      );
      final controller = tester.state<InvitationSelectionController>(
        find.byType(InvitationSelection),
      );
      controller.presentationPhonebookContactNotifier.value = Right(
        PresentationContactsSuccess(
          contacts: [PresentationContact(matrixId: matrixId, displayName: 'X')],
          keyword: '',
        ),
      );
      await tester.pump();
      return controller;
    }

    testWidgets('whenBannedIsTapped_explainsAndStaysUnselected', (
      tester,
    ) async {
      final controller = await showPhoneContact(tester, banned);

      await tester.tap(find.byType(PersonPickerRow));
      await tester.pump();

      expect(
        find.textContaining('An admin removed this person.'),
        findsOneWidget,
      );
      expect(controller.selectedContactsMapNotifier.contactsList, isEmpty);
    });

    testWidgets('whenBannedAfterShown_tapExplainsAndStaysUnselected', (
      tester,
    ) async {
      const bannedLater = '@later:server';
      final controller = await showPhoneContact(tester, bannedLater);
      addMember(shownRoom, bannedLater, 'ban');

      await tester.tap(find.byType(PersonPickerRow));
      await tester.pump();

      expect(
        find.textContaining('An admin removed this person.'),
        findsOneWidget,
      );
      expect(controller.selectedContactsMapNotifier.contactsList, isEmpty);
    });

    testWidgets('whenBanned_isGreyedOut', (tester) async {
      await showPhoneContact(tester, banned);

      expect(
        tester
            .widget<Opacity>(
              find
                  .ancestor(
                    of: find.byType(PersonPickerRow),
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity,
        LinagoraStateLayer.disabledContentOpacity,
      );
    });

    testWidgets('whenNotBanned_isNotGreyedOutAndCanBeSelected', (tester) async {
      final controller = await showPhoneContact(tester, '@plain:server');

      expect(
        find.ancestor(
          of: find.byType(PersonPickerRow),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Opacity &&
                w.opacity == LinagoraStateLayer.disabledContentOpacity,
          ),
        ),
        findsNothing,
      );
      await tester.tap(find.byType(PersonPickerRow));
      await tester.pump();

      expect(
        controller.selectedContactsMapNotifier.contactsList.map(
          (c) => c.matrixId,
        ),
        ['@plain:server'],
      );
    });

    Future<InvitationSelectionController> searchFor(
      WidgetTester tester,
      String matrixId,
    ) async {
      final controller = await showPhoneContact(tester, '@other:server');
      controller.textEditingController.text = matrixId;
      await tester.pump();
      return controller;
    }

    Finder searchRow(String matrixId) => find.byKey(ValueKey(matrixId));

    testWidgets('whenBannedInSearchResults_isGreyedOut', (tester) async {
      await searchFor(tester, banned);

      expect(
        find.ancestor(
          of: searchRow(banned),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Opacity &&
                w.opacity == LinagoraStateLayer.disabledContentOpacity,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('whenBannedInSearchResults_tapExplainsAndStaysUnselected', (
      tester,
    ) async {
      final controller = await searchFor(tester, banned);

      await tester.tap(searchRow(banned));
      await tester.pump();

      expect(
        find.textContaining('An admin removed this person.'),
        findsOneWidget,
      );
      expect(controller.selectedContactsMapNotifier.contactsList, isEmpty);
    });

    testWidgets('whenBannedAfterSearchShown_tapExplainsAndStaysUnselected', (
      tester,
    ) async {
      const bannedLater = '@later:server';
      final controller = await searchFor(tester, bannedLater);
      addMember(shownRoom, bannedLater, 'ban');

      await tester.tap(searchRow(bannedLater));
      await tester.pump();

      expect(
        find.textContaining('An admin removed this person.'),
        findsOneWidget,
      );
      expect(controller.selectedContactsMapNotifier.contactsList, isEmpty);
    });

    testWidgets('whenNotBannedInSearchResults_canBeSelected', (tester) async {
      final controller = await searchFor(tester, '@plain:server');

      expect(
        find.ancestor(
          of: searchRow('@plain:server'),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Opacity &&
                w.opacity == LinagoraStateLayer.disabledContentOpacity,
          ),
        ),
        findsNothing,
      );
      await tester.tap(searchRow('@plain:server'));
      await tester.pump();

      expect(
        controller.selectedContactsMapNotifier.contactsList.map(
          (c) => c.matrixId,
        ),
        ['@plain:server'],
      );
    });

    testWidgets('whenBanIsOnlyOnTheServer_tapExplainsAndStaysUnselected', (
      tester,
    ) async {
      const unloaded = '@unloaded:server';
      await openInvitation(
        tester,
        setUpRoom: (room) => room.membership = Membership.invite,
        setUpClient: (client) =>
            when(
              client.getMembersByRoom(_roomId, membership: Membership.ban),
            ).thenAnswer(
              (_) async => [
                MatrixEvent(
                  type: EventTypes.RoomMember,
                  content: {'membership': 'ban'},
                  stateKey: unloaded,
                  senderId: '@admin:server',
                  eventId: r'$ban',
                  originServerTs: DateTime(2026),
                ),
              ],
            ),
      );
      final controller = tester.state<InvitationSelectionController>(
        find.byType(InvitationSelection),
      );
      controller.textEditingController.text = unloaded;
      await tester.pump();

      await tester.tap(searchRow(unloaded));
      await tester.pump();

      expect(
        find.textContaining('An admin removed this person.'),
        findsOneWidget,
      );
      expect(controller.selectedContactsMapNotifier.contactsList, isEmpty);
    });

    testWidgets('whenAlreadyInTheRoom_isDisabledAndCannotBeSelected', (
      tester,
    ) async {
      final controller = await showPhoneContact(tester, member);

      expect(
        tester.widget<PersonPickerRow>(find.byType(PersonPickerRow)).enabled,
        isFalse,
      );
      await tester.tap(find.byType(PersonPickerRow));
      await tester.pump();

      expect(controller.selectedContactsMapNotifier.contactsList, isEmpty);
    });
  });
}
