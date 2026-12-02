import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Provider;
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:twake_chat/domain/profile/usecases/fetch_own_profile_usecase.dart';
import 'package:twake_chat/domain/profile/usecases/fetch_own_profile_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/twake_supported_provider.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/matrix.dart';

import 'settings_fakes.dart';

class _FakeMatrix extends Fake implements MatrixState {
  _FakeMatrix(this.client);

  @override
  final Client client;

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      '_FakeMatrix';
}

typedef _Active = ({Client? client, String? userId});

/// The two providers that tell the active account, driven like the app does
/// on a switch: no user id while switching, the client still the old one.
class _FakeAccountSwitch extends Notifier<_Active> {
  _FakeAccountSwitch(this._first);

  final Client _first;

  @override
  _Active build() => (client: _first, userId: _first.userID);

  void switching() => state = (client: state.client, userId: null);

  void activate(Client client) =>
      state = (client: client, userId: client.userID);
}

/// The app around Settings: one provider scope for the whole session, and a
/// tab body that is Settings or, when another tab is active, a SizedBox.
class SettingsTab {
  SettingsTab(this.tester, this.profiles, {required this.client});

  final WidgetTester tester;
  final FakeOwnProfiles profiles;
  final FakeSettingsClient client;
  final _active = ValueNotifier(true);
  late final _switch = NotifierProvider<_FakeAccountSwitch, _Active>(
    () => _FakeAccountSwitch(client),
  );

  Future<void> open() async {
    addTearDown(_active.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeMatrixClientProvider.overrideWith(
            (ref) => ref.watch(_switch.select((s) => s.client)),
          ),
          activeUserIdProvider.overrideWith(
            (ref) => ref.watch(_switch.select((s) => s.userId)),
          ),
          fetchOwnProfileUseCaseProvider.overrideWith(
            (ref) => FetchOwnProfileUseCase(
              profiles.through(ref.watch(activeMatrixClientProvider)),
            ),
          ),
          twakeSupportedProvider.overrideWithValue(false),
        ],
        child: Provider<MatrixState>.value(
          value: _FakeMatrix(client),
          child: MaterialApp(
            theme: ThemeData(
              extensions: [LinagoraTextThemeExtension.material()],
            ),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: ValueListenableBuilder<bool>(
              valueListenable: _active,
              builder: (_, active, _) =>
                  active ? const Settings() : const SizedBox(),
            ),
          ),
        ),
      ),
    );
  }

  /// Lets the first visit load everything it loads.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
  }

  Future<void> leave() async {
    _active.value = false;
    await tester.pump();
    expect(find.byType(Settings), findsNothing);
  }

  /// Back to Settings: a single frame, nothing else is awaited.
  Future<void> comeBack() async {
    _active.value = true;
    await tester.pump();
  }

  /// The account switch of the app: a frame with nobody active, then the new
  /// account active, one frame each. Settings stays on screen.
  Future<void> switchTo(Client next) async {
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(Settings)),
    );
    final account = scope.read(_switch.notifier);
    account.switching();
    await tester.pump();
    account.activate(next);
    await tester.pump();
  }

  Uri? get shownAvatar => tester.widget<Avatar>(find.byType(Avatar)).mxContent;
}
