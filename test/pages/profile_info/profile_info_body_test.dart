import 'package:dartz/dartz.dart' hide State;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/data/room_members/repositories/room_members_repository_impl.provider.dart';
import 'package:twake_chat/domain/exception/report/report_exception.dart';
import 'package:twake_chat/domain/report/usecases/report_user_usecase.dart';
import 'package:twake_chat/domain/report/usecases/report_user_usecase.provider.dart';
import 'package:twake_chat/domain/room_members/exceptions/room_members_exception.dart';
import 'package:twake_chat/domain/usecase/user_info/get_user_info_interactor.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_info_body.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_info_contact_rows.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/transfer_ownership_controller.dart';
import 'package:twake_chat/pages/shared_chats/providers/shared_chats_provider.dart';
import 'package:twake_chat/pages/shared_chats/widgets/shared_chats_section.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/user_extension.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../../domain/report/fake_report_repository.dart';
import '../chat_details/fake_room_members_repository.dart';
import '../shared_chats/shared_chat_fixture.dart';

const _dialogChromeAllowance = 72.0;

class _FakeGetUserInfoInteractor extends Fake implements GetUserInfoInteractor {
  @override
  Stream<Either<Failure, Success>> execute({String? userId}) =>
      const Stream.empty();
}

class _FakeClient extends Fake implements Client {
  @override
  String get userID => '@me:example.com';

  @override
  Map<String, CachedPresence> get presences => {};
}

class _FakeRoom extends Fake implements Room {
  @override
  final Client client = _FakeClient();

  @override
  PowerLevel get ownPowerLevel => PowerLevel(50);

  @override
  bool get canBan => true;

  @override
  String get id => '!room:example.com';

  @override
  StrippedStateEvent? getState(String typeKey, [String stateKey = '']) => null;
}

class _FakeUser extends Fake implements User {
  _FakeUser(this.membership, {this.id = '@member:example.com', this.banError});

  final Object? banError;

  @override
  Future<void> ban() async {
    if (banError != null) throw banError!;
  }

  @override
  final Membership membership;

  @override
  final String id;

  @override
  final Room room = _FakeRoom();

  @override
  PowerLevel get powerLevel => PowerLevel(0);

  @override
  bool get canBan => room.canBan && powerLevel < room.ownPowerLevel;

  @override
  Uri? get avatarUrl => null;

  @override
  String calcDisplayname({
    bool? formatLocalpart,
    bool? mxidLocalPartFallback,
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  }) => 'Member';
}

Future<void> _pumpProfileBody(
  WidgetTester tester,
  User user, {
  FakeReportRepository? repository,
  VoidCallback? onNewChatOpen,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        matrixClientProvider.overrideWithValue(_FakeClient()),
        reportUserUseCaseProvider.overrideWithValue(
          ReportUserUseCase(repository ?? FakeReportRepository()),
        ),
        sharedChatsProvider(user.id).overrideWith(
          (ref) => Stream.value([
            sharedChatFixture(roomId: '!team:example.com', name: 'Team'),
          ]),
        ),
      ],
      child: MaterialApp(
        navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProfileInfoBody(user: user, onNewChatOpen: onNewChatOpen),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  _chatsInCommonTests();

  setUp(() {
    GetIt.instance.registerSingleton(ResponsiveUtils());
    GetIt.instance.registerSingleton<GetUserInfoInteractor>(
      _FakeGetUserInfoInteractor(),
    );
  });

  tearDown(GetIt.instance.reset);

  group('member profile dialog', () {
    Future<void> openDialog(WidgetTester tester, Size window) async {
      tester.view.physicalSize = window;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [matrixClientProvider.overrideWithValue(_FakeClient())],
          child: MaterialApp(
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
            localizationsDelegates: L10n.localizationsDelegates,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => _FakeUser(
                    Membership.join,
                  ).openProfileView(context: context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('is as tall as a short profile, not as the window', (
      tester,
    ) async {
      await openDialog(tester, const Size(1024, 1366));

      final content = tester
          .getSize(
            find
                .descendant(
                  of: find.descendant(
                    of: find.byType(ProfileInfoBody),
                    matching: find.byType(SingleChildScrollView),
                  ),
                  matching: find.byType(Column),
                )
                .first,
          )
          .height;
      final dialog = tester
          .getSize(
            find
                .descendant(
                  of: find.byType(AlertDialog),
                  matching: find.byType(Material),
                )
                .first,
          )
          .height;

      expect(tester.takeException(), isNull);
      expect(dialog, lessThan(content + _dialogChromeAllowance));
    });

    testWidgets('scrolls a profile taller than the window without overflow', (
      tester,
    ) async {
      await openDialog(tester, const Size(1400, 200));

      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(ProfileInfoBody),
          matching: find.byType(Scrollable),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(scrollable.position.viewportDimension, greaterThan(0));
      expect(scrollable.position.maxScrollExtent, greaterThan(0));
    });

    testWidgets('keeps the close button off the scrolling content', (
      tester,
    ) async {
      await openDialog(tester, const Size(1400, 300));

      final close = tester.getRect(
        find.ancestor(
          of: find.byIcon(Icons.close),
          matching: find.byType(IconButton),
        ),
      );
      final body = tester.getRect(find.byType(ProfileInfoBody));

      expect(tester.takeException(), isNull);
      expect(close.overlaps(body), isFalse);
    });

    testWidgets('closes from its close button', (tester) async {
      await openDialog(tester, const Size(1024, 768));

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(ProfileInfoBody), findsNothing);
    });
  });

  group('ProfileInfoBody remove from group action', () {
    final cases = [
      (Membership.join, true),
      (Membership.invite, true),
      (Membership.ban, false),
      (Membership.leave, false),
    ];
    for (final (membership, isOffered) in cases) {
      final outcome = isOffered ? 'is offered' : 'is not offered';

      testWidgets('$outcome for a ${membership.name} member', (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [matrixClientProvider.overrideWithValue(_FakeClient())],
            child: MaterialApp(
              theme: ThemeData(
                extensions: [LinagoraTextThemeExtension.material()],
              ),
              localizationsDelegates: L10n.localizationsDelegates,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: ProfileInfoBody(user: _FakeUser(membership)),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const Key('profile_action_removeFromGroup')),
          isOffered ? findsOneWidget : findsNothing,
        );
      });
    }
  });

  group('ProfileInfoBody remove from group failure', () {
    testWidgets('shows the localized error once and keeps the user', (
      tester,
    ) async {
      final navigatorKey = TwakeApp.routerKey = GlobalKey<NavigatorState>();
      final user = _FakeUser(
        Membership.join,
        banError: MatrixException(
          http.Response('{"errcode":"M_FORBIDDEN","error":"Nope"}', 403),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [matrixClientProvider.overrideWithValue(_FakeClient())],
          child: MaterialApp(
            navigatorKey: navigatorKey,
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
            locale: const Locale('en'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(child: ProfileInfoBody(user: user)),
            ),
          ),
        ),
      );
      // The action closes the warning dialog that asked for confirmation.
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const SizedBox()),
      );
      await tester.pumpAndSettle();

      final action = find.byKey(
        const Key('profile_action_removeFromGroup'),
        skipOffstage: false,
      );
      tester.widget<InkWell>(action).onTap!();
      await tester.pumpAndSettle();

      expect(find.text('No permission'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byKey(const Key('profile_action_removeFromGroup')), findsOne);
    });
  });

  group('ProfileInfoBody report user action', () {
    const reportUserKey = Key('profile_action_reportUser');
    late FakeReportRepository repository;

    setUp(() => repository = FakeReportRepository());

    Future<void> pumpBody(WidgetTester tester, User user) =>
        _pumpProfileBody(tester, user, repository: repository);

    Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('is offered on another member profile', (tester) async {
      await pumpBody(tester, _FakeUser(Membership.join));

      expect(find.byKey(reportUserKey), findsOneWidget);
    });

    testWidgets('is not offered on the own profile', (tester) async {
      await pumpBody(tester, _FakeUser(Membership.join, id: '@me:example.com'));

      expect(find.byKey(reportUserKey), findsNothing);
    });

    testWidgets('sends a user report only after confirmation', (tester) async {
      await pumpBody(tester, _FakeUser(Membership.join));

      await tapAndSettle(tester, find.byKey(reportUserKey));
      expect(find.text('What’s the issue with this user?'), findsOneWidget);
      await tapAndSettle(tester, find.text('Spam'));
      expect(repository.userReports, isEmpty);
      await tapAndSettle(tester, find.text('Send Report'));

      expect(repository.userReports, [
        (userId: '@member:example.com', reason: 'Spam'),
      ]);
      expect(repository.roomReports, isEmpty);
      expect(find.text('Report sent to the server admins'), findsOneWidget);
    });

    testWidgets('tells the user when the server cannot take it', (
      tester,
    ) async {
      repository.reportUserError = ReportNotSupportedException(
        cause: Exception('M_UNRECOGNIZED'),
      );
      await pumpBody(tester, _FakeUser(Membership.join));

      await tapAndSettle(tester, find.byKey(reportUserKey));
      await tapAndSettle(tester, find.text('Spam'));
      await tapAndSettle(tester, find.text('Send Report'));

      expect(
        find.text('Your server doesn’t support this report yet'),
        findsOneWidget,
      );
      expect(find.text('Send this report?'), findsNothing);
      expect(repository.userReports, isEmpty);
    });
  });

  group('ProfileInfoBody transfer ownership failure', () {
    final cases = [
      (
        const RoomMembersPermissionDeniedException(),
        (L10n l10n) => l10n.permissionErrorChangeRole,
      ),
      (
        const RoomMembersFailedException('No power levels'),
        (L10n l10n) => l10n.oopsSomethingWentWrong,
      ),
    ];
    for (final (error, message) in cases) {
      testWidgets('shows the snackbar for ${error.runtimeType}', (
        tester,
      ) async {
        final repository = FakeRoomMembersRepository();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              matrixClientProvider.overrideWithValue(_FakeClient()),
              roomMembersRepositoryProvider.overrideWithValue(repository),
            ],
            child: MaterialApp(
              navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
              theme: ThemeData(
                extensions: [LinagoraTextThemeExtension.material()],
              ),
              locale: const Locale('en'),
              localizationsDelegates: L10n.localizationsDelegates,
              supportedLocales: L10n.supportedLocales,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: ProfileInfoBody(user: _FakeUser(Membership.join)),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final body = tester.element(find.byType(ProfileInfoBody));
        final container = ProviderScope.containerOf(body);

        final transfer = container
            .read(
              transferOwnershipControllerProvider('!room:example.com').notifier,
            )
            .transfer('@member:example.com');
        await tester.pump();
        repository.pending.completeError(error);
        await transfer;
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        expect(find.text(message(L10n.of(body)!)), findsOneWidget);
      });
    }
  });
}

void _chatsInCommonTests() {
  group('ProfileInfoBody chats in common', () {
    testWidgets('are shown on another member profile', (tester) async {
      await _pumpProfileBody(tester, _FakeUser(Membership.join));

      expect(find.text('Chats in common'), findsOneWidget);
      expect(find.text('Team'), findsOneWidget);
    });

    testWidgets('line up with the Matrix ID card', (tester) async {
      await _pumpProfileBody(tester, _FakeUser(Membership.join));

      Rect cardIn(Type section, Type card) => tester.getRect(
        find
            .descendant(of: find.byType(section), matching: find.byType(card))
            .first,
      );
      final matrixIdCard = cardIn(ProfileInfoContactRows, DecoratedBox);
      final sharedChatsCard = cardIn(SharedChatsSection, Material);

      expect(sharedChatsCard.left, matrixIdCard.left);
      expect(sharedChatsCard.right, matrixIdCard.right);
    });

    testWidgets('are not shown on the own profile', (tester) async {
      await _pumpProfileBody(
        tester,
        _FakeUser(Membership.join, id: '@me:example.com'),
      );

      expect(find.text('Chats in common'), findsNothing);
    });

    testWidgets('can close the profile before opening a room', (tester) async {
      void closeProfile() {}

      await _pumpProfileBody(
        tester,
        _FakeUser(Membership.join),
        onNewChatOpen: closeProfile,
      );

      expect(
        tester
            .widget<SharedChatsSection>(find.byType(SharedChatsSection))
            .onNewChatOpen,
        closeProfile,
      );
    });
  });
}
