import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/data/profile/repositories/profile_repository_impl.provider.dart';
import 'package:twake_chat/data/repository/capabilities/server_capabilities_repository.provider.dart';
import 'package:twake_chat/data/repository/user_info_repository.provider.dart';
import 'package:twake_chat/domain/capabilities/models/profile_edit_capabilities.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/domain/repository/capabilities/server_capabilities_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/my_status/my_status_page.dart';
import 'package:twake_chat/pages/settings_dashboard/settings_profile/settings_profile.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../../../domain/presence/fake_own_status_repository.dart';
import '../../../domain/profile/fake_profile_repository.dart';
import '../../../domain/user_info/fake_user_info_repository.dart';

class _FakeClient extends Fake implements Client {
  @override
  String? get userID => '@alice:server';
}

class _EditableCapabilities implements ServerCapabilitiesRepository {
  @override
  Future<ProfileEditCapabilities> fetchProfileEditCapabilities() async =>
      const ProfileEditCapabilities(
        canEditAvatar: true,
        canEditDisplayName: true,
      );
}

void main() {
  const alice = AccountProfile(userId: '@alice:server', displayName: 'Alice');
  late FakeProfileRepository repository;

  setUp(() {
    repository = FakeProfileRepository(profile: alice);
    GetIt.instance.registerSingleton(ResponsiveUtils());
  });

  tearDown(() => GetIt.instance.reset());

  testWidgets('save_whenTheServerRejects_showsTheErrorAndKeepsTheName', (
    tester,
  ) async {
    // Arrange
    await _pumpScreen(tester, repository);
    repository.writeError = Exception('M_FORBIDDEN');
    await tester.enterText(find.widgetWithText(TextField, 'Alice'), 'Alicia');
    await tester.pump();

    // Act
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Assert
    expect(find.text('Exception: M_FORBIDDEN'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Alicia'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.byType(ProgressDialog), findsNothing);
    expect(repository.announced, isEmpty);
  });

  testWidgets('removeAvatar_whenTheServerFails_showsTheErrorAndKeepsIt', (
    tester,
  ) async {
    // Arrange
    repository.profile = alice.copyWith(
      avatarUrl: Uri.parse('mxc://server/avatar'),
    );
    await _pumpScreen(tester, repository);
    repository.writeError = Exception('network');
    await tester.tap(find.byIcon(Icons.edit));
    await tester.pumpAndSettle();

    // Act
    await tester.tap(find.text('Remove your avatar'));
    await tester.pumpAndSettle();

    // Assert
    expect(find.text('Exception: network'), findsOneWidget);
    expect(find.byType(ProgressDialog), findsNothing);
    expect(repository.writes, [null]);
    expect(repository.announced, isEmpty);
  });

  for (final size in const [Size(400, 900), Size(1400, 900)]) {
    testWidgets('Set my status shows the status and opens on $size', (
      tester,
    ) async {
      await _pumpScreen(tester, repository, size: size);
      expect(find.text('Available · Lunch'), findsOneWidget);

      await tester.tap(find.text('Set my status'));
      await tester.pumpAndSettle();

      expect(find.byType(MyStatusPage), findsOneWidget);
    });
  }
}

Future<void> _pumpScreen(
  WidgetTester tester,
  FakeProfileRepository repository, {
  Size size = const Size(400, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      matrixClientProvider.overrideWithValue(_FakeClient()),
      activeUserIdProvider.overrideWith((ref) => '@alice:server'),
      profileRepositoryProvider.overrideWithValue(repository),
      serverCapabilitiesRepositoryProvider.overrideWithValue(
        _EditableCapabilities(),
      ),
      userInfoRepositoryProvider.overrideWithValue(FakeUserInfoRepository()),
      loginHomeserverSummaryProvider.overrideWithBuild((_, _) => null),
      ownStatusRepositoryProvider(
        '@alice:server',
      ).overrideWithValue(FakeOwnStatusRepository(message: 'Lunch')),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: TwakeApp.routerKey = GlobalKey<NavigatorState>(),
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: const SettingsProfile(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
