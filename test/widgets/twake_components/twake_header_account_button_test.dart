import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/contact/datasources/matrix_profile_datasource.dart';
import 'package:twake_chat/event/twake_inapp_event_types.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/presentation/widget_keys/navigation_keys.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_header_account_button.dart';

class _FakeClient extends Fake implements Client {
  @override
  final CachedStreamController<BasicEvent> onAccountData =
      CachedStreamController();

  void announce(String displayName) => onAccountData.add(
    BasicEvent(
      type: TwakeInappEventTypes.uploadAvatarEvent,
      content: Profile(userId: _me, displayName: displayName).toJson(),
    ),
  );
}

const _me = '@alice:example.org';

final _avatar = find.byKey(NavigationKeys.accountAvatar.key);

Finder _initials(String text) =>
    find.descendant(of: _avatar, matching: find.text(text));

/// The button behind a container whose active client the test changes, the
/// user id staying [_me] while a client is active.
Future<ProviderContainer> _pump(
  WidgetTester tester,
  Client? Function() active,
) async {
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      activeMatrixClientProvider.overrideWith((ref) => active()),
      activeUserIdProvider.overrideWith(
        (ref) => ref.watch(activeMatrixClientProvider) == null ? null : _me,
      ),
      matrixUserProfileProvider(_me).overrideWith(
        (ref) async =>
            const MatrixUserProfile(matrixId: _me, displayName: 'Alice Martin'),
      ),
      personPresenceProvider(_me).overrideWith((ref) => Stream.value(null)),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
        locale: const Locale('en'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(body: TwakeHeaderAccountButton(onTap: () {})),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDown(() => GetIt.instance.reset());

  testWidgets('the last account logging out while the button is shown '
      'raises no error', (tester) async {
    Client? active = _FakeClient();
    final container = await _pump(tester, () => active);
    expect(_initials('AM'), findsOneWidget);

    active = null;
    container.invalidate(activeMatrixClientProvider);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('after a switch of client, a profile change on the new '
      'client shows and one on the previous client does not', (tester) async {
    final previous = _FakeClient();
    final next = _FakeClient();
    Client? active = previous;
    final container = await _pump(tester, () => active);

    active = next;
    container.invalidate(activeMatrixClientProvider);
    await tester.pumpAndSettle();

    previous.announce('Old Name');
    await tester.pumpAndSettle();
    expect(_initials('ON'), findsNothing);

    next.announce('Bob Stone');
    await tester.pumpAndSettle();
    expect(_initials('BS'), findsOneWidget);
  });

  testWidgets('a tab opened after another shows the avatar from its first '
      'frame', (tester) async {
    final container = await _pump(tester, _FakeClient.new);
    expect(_initials('AM'), findsOneWidget);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          locale: const Locale('en'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: TwakeHeaderAccountButton(key: UniqueKey(), onTap: () {}),
          ),
        ),
      ),
    );

    expect(_initials('AM'), findsOneWidget);
  });
}
