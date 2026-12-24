import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/dialog/confirmation_dialog_builder.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/repository/federation_configurations_repository.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/background_push.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_app.dart';

import '../data/chat_backup/fake_key_backup.dart';
import '../fake_client.dart';

class _OverwrittenClient extends Fake implements Client {
  _OverwrittenClient(
    this.deviceID,
    this._backup, {
    this.userID = '@overwritten:x',
    this.accountDataLoading,
  });

  final FakeKeyBackup _backup;
  int logouts = 0;
  bool logged = true;

  @override
  final String deviceID;

  @override
  final String userID;

  @override
  final Future<void>? accountDataLoading;

  @override
  Encryption? get encryption => _backup.encryption;

  @override
  DatabaseApi get database => _backup.database;

  @override
  bool isLogged() => logged;

  @override
  Future<void> logout() async => logouts++;
}

class _FakeFederationConfigurations extends Fake
    implements FederationConfigurationsRepository {
  @override
  Future<void> deleteFederationConfigurations(String userId) async {}
}

void main() {
  final l10n = lookupL10n(const Locale('en'));
  late BackgroundPush push;
  var devices = 0;

  setUp(() async {
    push = BackgroundPush.clientOnly(await getClient());
    getIt.registerSingleton<ResponsiveUtils>(ResponsiveUtils());
    getIt.registerSingleton<FederationConfigurationsRepository>(
      _FakeFederationConfigurations(),
    );
  });

  tearDown(getIt.reset);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> showApp(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      navigatorKey: TwakeApp.routerKey,
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: const Scaffold(),
    ),
  );

  Finder renewalPrompt() => find.text(l10n.deviceIdentityRenewTitle);

  Future<void> startRenewal(
    WidgetTester tester,
    _OverwrittenClient client,
  ) async {
    await showApp(tester);
    push.renewOverwrittenSession(client);
    await settle(tester);
  }

  Future<_OverwrittenClient> renew(
    WidgetTester tester,
    FakeKeyBackup backup,
  ) async {
    final client = _OverwrittenClient('DEVICE${devices++}', backup);
    await startRenewal(tester, client);
    await tester.tap(find.text(l10n.ok));
    await settle(tester);
    return client;
  }

  Future<void> choose(WidgetTester tester, Finder choice) async {
    await tester.tap(choice);
    await settle(tester);
  }

  testWidgets('signs out once every batch of keys is saved', (tester) async {
    final backup = FakeKeyBackup(waiting: 120);

    final client = await renew(tester, backup);

    expect(backup.waiting, isEmpty);
    expect(client.logouts, 1);
  });

  testWidgets('a failed backup is told before signing out', (tester) async {
    final backup = FakeKeyBackup(waiting: 1, accepts: false);

    final client = await renew(tester, backup);

    expect(find.text(l10n.keyBackupFailedTitle), findsOneWidget);
    expect(client.logouts, 0);

    backup.accepts = true;
    await choose(tester, find.text(l10n.retry));

    expect(backup.waiting, isEmpty);
    expect(client.logouts, 1);
  });

  testWidgets('Sign out anyway signs out', (tester) async {
    final client = await renew(
      tester,
      FakeKeyBackup(waiting: 1, accepts: false),
    );

    await choose(tester, find.text(l10n.signOutAnyway));

    expect(client.logouts, 1);
  });

  testWidgets('closing the warning postpones the renewal to the next launch', (
    tester,
  ) async {
    final client = await renew(
      tester,
      FakeKeyBackup(waiting: 1, unlocked: false),
    );
    expect(find.text(l10n.keyBackupLockedTitle), findsOneWidget);

    await choose(
      tester,
      find.descendant(
        of: find.byType(ConfirmationDialogBuilder),
        matching: find.byType(IconButton),
      ),
    );
    push.renewOverwrittenSession(client);
    await settle(tester);

    expect(renewalPrompt(), findsNothing);
    expect(client.logouts, 0);
  });

  testWidgets('a session ended meanwhile is not signed out again', (
    tester,
  ) async {
    final client = await renew(
      tester,
      FakeKeyBackup(waiting: 1, accepts: false),
    );

    client.logged = false;
    await choose(tester, find.text(l10n.signOutAnyway));

    expect(client.logouts, 0);
  });

  testWidgets('two accounts with the same device id are both asked', (
    tester,
  ) async {
    final device = 'DEVICE${devices++}';
    for (final userId in ['@first:x', '@second:x']) {
      await startRenewal(
        tester,
        _OverwrittenClient(device, FakeKeyBackup(), userID: userId),
      );

      expect(renewalPrompt(), findsOneWidget);
      await choose(tester, find.text(l10n.ok));
    }
  });

  testWidgets('a warning with no screen to show it on is not used up', (
    tester,
  ) async {
    final loading = Completer<void>();
    final client = _OverwrittenClient(
      'DEVICE${devices++}',
      FakeKeyBackup(waiting: 1, accepts: false),
      accountDataLoading: loading.future,
    );
    await startRenewal(tester, client);
    await choose(tester, find.text(l10n.ok));

    await tester.pumpWidget(const SizedBox());
    loading.complete();
    await settle(tester);
    expect(client.logouts, 0);

    await startRenewal(tester, client);
    expect(renewalPrompt(), findsOneWidget);
  });

  testWidgets('names the account when it is not the one shown', (tester) async {
    final client = _OverwrittenClient(
      'DEVICE${devices++}',
      FakeKeyBackup(waiting: 1, accepts: false),
      userID: '@other:x',
    );

    await startRenewal(tester, client);
    expect(find.textContaining('@other:x'), findsOneWidget);
    await choose(tester, find.text(l10n.ok));

    expect(find.text(l10n.keyBackupFailedTitle), findsOneWidget);
    expect(find.textContaining('@other:x'), findsOneWidget);
  });
}
