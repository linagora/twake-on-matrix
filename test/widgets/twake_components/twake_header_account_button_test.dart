import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:twake_chat/data/contact/datasources/matrix_profile_datasource.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/domain/profile/usecases/save_own_profile_usecase.provider.dart';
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

  String? displayName = 'Alice Martin';

  void announce(String? displayName) {
    this.displayName = displayName;
    onAccountData.add(
      BasicEvent(
        type: TwakeInappEventTypes.uploadAvatarEvent,
        content: Profile(userId: _me, displayName: displayName).toJson(),
      ),
    );
  }
}

class _LoggedInClient extends Client {
  _LoggedInClient({required super.database, required super.httpClient})
    : super('account_button_test');

  @override
  String? get userID => _me;
}

Future<Client> _serverClient(
  String displayName, {
  bool Function()? isOnline,
}) async {
  sqfliteFfiInit();
  final fields = {'displayname': displayName};
  final client = _LoggedInClient(
    database: await MatrixSdkDatabase.init(
      'account_button_test',
      database: await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      ),
      sqfliteFactory: databaseFactoryFfi,
    ),
    httpClient: MockClient((request) async {
      if (isOnline?.call() == false) throw http.ClientException('offline');
      if (request.method == 'PUT') {
        fields.addAll(Map<String, String>.from(jsonDecode(request.body)));
        return http.Response('{}', 200);
      }
      return http.Response(jsonEncode(fields), 200);
    }),
  );
  client.homeserver = Uri.parse('https://example.org');
  client.accessToken = 'token';
  return client;
}

const _me = '@alice:example.org';

final _avatar = find.byKey(NavigationKeys.accountAvatar.key);

Finder _initials(String text) =>
    find.descendant(of: _avatar, matching: find.text(text));

Future<void> _pumpTab(
  WidgetTester tester,
  ProviderContainer container, {
  List<Key>? tabs,
}) => tester.pumpWidget(
  UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Scaffold(
        body: Column(
          children: [
            for (final key in tabs ?? [UniqueKey()])
              TwakeHeaderAccountButton(key: key, onTap: () {}),
          ],
        ),
      ),
    ),
  ),
);

Future<ProviderContainer> _pumpServerTab(
  WidgetTester tester,
  Client client,
) async {
  addTearDown(() => tester.runAsync(client.database.close));
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      activeMatrixClientProvider.overrideWithValue(client),
      activeUserIdProvider.overrideWithValue(_me),
      personPresenceProvider(_me).overrideWith((ref) => Stream.value(null)),
    ],
  );
  await _pumpTab(tester, container);
  await _settle(tester);
  return container;
}

Future<void> _settle(WidgetTester tester, {VoidCallback? onFrame}) async {
  for (var i = 0; i < 10; i++) {
    onFrame?.call();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

/// The button behind a container whose active client the test changes, the
/// user id staying [_me] while a client is active.
Future<ProviderContainer> _pump(
  WidgetTester tester,
  _FakeClient? Function() active,
) async {
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      activeMatrixClientProvider.overrideWith((ref) => active()),
      activeUserIdProvider.overrideWith(
        (ref) => ref.watch(activeMatrixClientProvider) == null ? null : _me,
      ),
      matrixUserProfileProvider(_me).overrideWith(
        (ref) async => MatrixUserProfile(
          matrixId: _me,
          displayName: active()?.displayName,
        ),
      ),
      personPresenceProvider(_me).overrideWith((ref) => Stream.value(null)),
    ],
  );
  await _pumpTab(tester, container);
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUp(() => GetIt.instance.registerSingleton(ResponsiveUtils()));
  tearDown(() => GetIt.instance.reset());

  testWidgets('the last account logging out while the button is shown '
      'raises no error', (tester) async {
    _FakeClient? active = _FakeClient();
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
    _FakeClient? active = previous;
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

    await _pumpTab(tester, container);

    expect(_initials('AM'), findsOneWidget);
  });

  testWidgets('a profile announced with neither name nor avatar replaces the '
      'shown one', (tester) async {
    final client = _FakeClient();
    await _pump(tester, () => client);
    expect(_initials('AM'), findsOneWidget);

    client.announce(null);
    await tester.pumpAndSettle();

    expect(_initials('AM'), findsNothing);
  });

  testWidgets('a tab opened once the connection is back shows the profile a '
      'failed lookup left out', (tester) async {
    var online = false;
    final client = (await tester.runAsync(
      () => _serverClient('Alice Martin', isOnline: () => online),
    ))!;
    final container = await _pumpServerTab(tester, client);
    expect(_initials('AM'), findsNothing);

    online = true;
    await _pumpTab(tester, container);
    await _settle(tester);

    expect(_initials('AM'), findsOneWidget);
  });

  testWidgets('a start without network shows the stored profile, which a new '
      'tab keeps on every frame', (tester) async {
    var online = true;
    final client = (await tester.runAsync(
      () => _serverClient('Alice Martin', isOnline: () => online),
    ))!;
    await tester.runAsync(() async {
      await client.getProfileFromUserId(_me);
      await client.database.markUserProfileAsOutdated(_me);
    });

    online = false;
    final container = await _pumpServerTab(tester, client);
    expect(_initials('AM'), findsOneWidget);

    await _pumpTab(tester, container);
    await _settle(
      tester,
      onFrame: () => expect(_initials('AM'), findsOneWidget),
    );
  });

  testWidgets('a tab opened after the user changed their name shows the new '
      'name', (tester) async {
    final client = (await tester.runAsync(
      () => _serverClient('Alice Martin'),
    ))!;
    final container = await _pumpServerTab(tester, client);
    expect(_initials('AM'), findsOneWidget);

    await tester.runAsync(
      () => container
          .read(saveOwnProfileUseCaseProvider)
          .execute(
            const AccountProfile(userId: _me, displayName: 'Alice Martin'),
            displayName: 'Bob Stone',
          ),
    );
    await _settle(tester);
    expect(_initials('BS'), findsOneWidget);

    await _pumpTab(tester, container);
    expect(_initials('BS'), findsOneWidget);
  });

  testWidgets('a name changed here, then on another device, shows on the '
      'mounted tab once another tab opens', (tester) async {
    const chats = ValueKey('chats');
    const contacts = ValueKey('contacts');
    final client = (await tester.runAsync(
      () => _serverClient('Alice Martin'),
    ))!;
    final container = await _pumpServerTab(tester, client);
    await _pumpTab(tester, container, tabs: [chats]);
    await _settle(tester);

    await tester.runAsync(
      () => container
          .read(saveOwnProfileUseCaseProvider)
          .execute(
            const AccountProfile(userId: _me, displayName: 'Alice Martin'),
            displayName: 'Bob Stone',
          ),
    );
    await _settle(
      tester,
      onFrame: () => expect(
        _initials('AM').evaluate().length + _initials('BS').evaluate().length,
        1,
      ),
    );
    expect(_initials('BS'), findsOneWidget);

    await tester.runAsync(() async {
      await client.setProfileField(_me, 'displayname', {
        'displayname': 'Carl Dupont',
      });
      await client.database.markUserProfileAsOutdated(_me);
    });
    await _pumpTab(tester, container, tabs: [chats, contacts]);
    await _settle(tester);

    expect(_initials('CD'), findsNWidgets(2));
  });
}
