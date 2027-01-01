import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Provider;
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:linagora_design_flutter/multiple_account/multiple_account_view.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart' show Provider;
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/data/profile/repositories/profile_repository_impl.provider.dart';
import 'package:twake_chat/data/repository/capabilities/server_capabilities_repository.provider.dart';
import 'package:twake_chat/data/repository/user_info_repository.provider.dart';
import 'package:twake_chat/domain/capabilities/models/profile_edit_capabilities.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/domain/repository/capabilities/server_capabilities_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile.dart';
import 'package:twake_chat/pages/twake_welcome/twake_welcome.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/layouts/agruments/switch_active_account_body_args.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/set_active_client_state.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../../domain/presence/fake_own_status_repository.dart';
import '../../domain/profile/fake_profile_repository.dart';
import '../../domain/user_info/fake_user_info_repository.dart';

const _aliceId = '@alice:server';
const _bobId = '@bob:server';
const _carolId = '@carol:server';
const _switchFailed = 'Oops, something went wrong';

class _FakeClient extends Fake implements Client {
  _FakeClient(this.userID, {this.loggedIn = true});

  @override
  final String userID;
  final bool loggedIn;

  @override
  String get clientName => userID;

  @override
  bool isLogged() => loggedIn;
}

class _FakeMatrixState extends Fake implements MatrixState {
  _FakeMatrixState(this.accountClients);

  @override
  final List<Client> accountClients;
  SetActiveClientState switchResult = SetActiveClientState.success;
  final List<Client?> switches = [];
  int cancelledLookups = 0;

  @override
  Client get client => accountClients.first;

  @override
  bool isSettledOn(Client target) => target == client;

  @override
  Future<SetActiveClientState> setActiveClient(Client? newClient) async {
    switches.add(newClient);
    return switchResult;
  }

  @override
  Future<void> cancelContactsLookup() async => cancelledLookups++;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrixState';
}

class _EditableCapabilities implements ServerCapabilitiesRepository {
  @override
  Future<ProfileEditCapabilities> fetchProfileEditCapabilities() async =>
      const ProfileEditCapabilities(
        canEditAvatar: true,
        canEditDisplayName: true,
      );
}

/// The profile settings, in a router, with the picker they open.
class _PickerRobot {
  _PickerRobot(this.tester);

  final WidgetTester tester;
  final alice = _FakeClient(_aliceId);
  final bob = _FakeClient(_bobId);
  final profiles = FakeProfileRepository(
    profile: const AccountProfile(userId: _aliceId, displayName: 'Alice'),
    accounts: const [
      AccountProfile(userId: _bobId, displayName: 'Bob'),
      AccountProfile(userId: _carolId),
      AccountProfile(userId: _aliceId, displayName: 'Alice'),
    ],
  );
  late final matrix = _FakeMatrixState([alice, bob, _FakeClient(_carolId)]);
  final Map<String, Object?> visited = {};

  Future<void> open() async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: _container(), child: _app()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch accounts'));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(String text) async {
    await tester.tap(
      find.descendant(of: find.byType(BottomSheet), matching: find.text(text)),
    );
    await tester.pumpAndSettle();
  }

  List<String> get shownIds => [
    for (final account in _view.accounts) account.accountId,
  ];

  List<String> get shownNames => [
    for (final account in _view.accounts) account.accountName,
  ];

  List<String> get activeIds => [
    for (final account in _view.accounts)
      if (account.isActive) account.accountId,
  ];

  List<Avatar> get avatars => [
    for (final account in _view.accounts) account.avatar as Avatar,
  ];

  MultipleAccountView get _view =>
      tester.widget(find.byType(MultipleAccountView));

  ProviderContainer _container() => ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      matrixClientProvider.overrideWithValue(alice),
      activeUserIdProvider.overrideWith((ref) => _aliceId),
      profileRepositoryProvider.overrideWithValue(profiles),
      serverCapabilitiesRepositoryProvider.overrideWithValue(
        _EditableCapabilities(),
      ),
      userInfoRepositoryProvider.overrideWithValue(FakeUserInfoRepository()),
      loginHomeserverSummaryProvider.overrideWithBuild((_, _) => null),
      ownStatusRepositoryProvider(
        _aliceId,
      ).overrideWithValue(FakeOwnStatusRepository()),
    ],
  );

  Widget _app() {
    final router = GoRouter(
      navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
      initialLocation: '/start',
      routes: [
        GoRoute(path: '/start', builder: (_, _) => const SettingsProfile()),
        for (final path in [
          '/rooms',
          const ProfileRoute().location,
          const AddAccountRoute().location,
        ])
          GoRoute(path: path, builder: (_, state) => _visit(path, state)),
      ],
    );
    addTearDown(router.dispose);
    return Provider<MatrixState>.value(
      value: matrix,
      child: MaterialApp.router(
        routerConfig: router,
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
      ),
    );
  }

  Widget _visit(String path, GoRouterState state) {
    visited[path] = state.extra;
    return const Scaffold();
  }
}

void main() {
  setUp(() {
    // Only the mobile layout has the button that opens the picker.
    PlatformInfos.isTestingForAndroid = true;
    GetIt.instance.registerSingleton(ResponsiveUtils());
  });

  tearDown(() {
    PlatformInfos.isTestingForAndroid = false;
    return GetIt.instance.reset();
  });

  testWidgets('open_listsTheActiveAccountFirstThenTheOthersInOrder', (
    tester,
  ) async {
    final robot = _PickerRobot(tester);

    await robot.open();

    expect(robot.shownIds, [_aliceId, _bobId, _carolId]);
    expect(robot.activeIds, [_aliceId]);
    expect(find.byIcon(Icons.check), findsOneWidget);
  });

  testWidgets('open_withoutADisplayName_leavesTheNameEmpty', (tester) async {
    final robot = _PickerRobot(tester);

    await robot.open();

    expect(robot.shownNames, ['Alice', 'Bob', '']);
    expect(robot.avatars.map((avatar) => avatar.name), ['Alice', 'Bob', '']);
  });

  testWidgets('open_showsTheLoadedOwnProfileAndTheAvatars', (tester) async {
    final robot = _PickerRobot(tester);
    final avatar = Uri.parse('mxc://server/alice');
    robot.profiles.profile = AccountProfile(
      userId: _aliceId,
      displayName: 'Alicia',
      avatarUrl: avatar,
    );

    await robot.open();

    expect(robot.shownNames.first, 'Alicia');
    expect(robot.avatars.map((a) => a.mxContent), [avatar, null, null]);
  });

  testWidgets('open_leavesOutTheAccountsWithoutASession', (tester) async {
    final robot = _PickerRobot(tester);
    robot.matrix.accountClients
      ..removeLast()
      ..add(_FakeClient(_carolId, loggedIn: false));

    await robot.open();

    expect(robot.shownIds, [_aliceId, _bobId]);
  });

  testWidgets('tap_onAnotherAccount_switchesToItAndOpensTheRooms', (
    tester,
  ) async {
    final robot = _PickerRobot(tester);
    await robot.open();

    await robot.tapText('Bob');

    expect(robot.matrix.switches, [robot.bob]);
    expect(robot.matrix.cancelledLookups, 1);
    expect(robot.visited, {
      '/rooms': SwitchActiveAccountBodyArgs(newActiveClient: robot.bob),
    });
    expect(find.byType(ProgressDialog), findsNothing);
  });

  testWidgets('tap_onTheActiveAccount_doesNotSwitch', (tester) async {
    final robot = _PickerRobot(tester);
    await robot.open();

    await robot.tapText('Alice');

    expect(robot.matrix.switches, isEmpty);
    expect(robot.visited, isEmpty);
  });

  for (final (result, message) in [
    (SetActiveClientState.unavailable, findsOneWidget),
    (SetActiveClientState.superseded, findsNothing),
  ]) {
    testWidgets('tap_whenTheSwitchIs${result.name}_staysOnTheScreen', (
      tester,
    ) async {
      final robot = _PickerRobot(tester);
      robot.matrix.switchResult = result;
      await robot.open();

      await robot.tapText('Bob');

      expect(robot.matrix.switches, [robot.bob]);
      expect(robot.visited, isEmpty);
      expect(find.textContaining(_switchFailed), message);
      expect(find.byType(ProgressDialog), findsNothing);
    });
  }

  testWidgets('addAnotherAccount_opensTheWelcomePage', (tester) async {
    final robot = _PickerRobot(tester);
    await robot.open();

    await robot.tapText('Add another account');

    final arg = robot.visited[const AddAccountRoute().location];
    expect(
      arg,
      isA<TwakeWelcomeArg>().having(
        (a) => a.twakeIdType,
        'twakeIdType',
        TwakeWelcomeType.otherAccounts,
      ),
    );
  });

  testWidgets('accountSettings_opensTheProfile', (tester) async {
    final robot = _PickerRobot(tester);
    await robot.open();

    await robot.tapText('Account settings');

    expect(robot.visited.keys, [const ProfileRoute().location]);
  });
}
