import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/analytics/matrix_analytics_consent_store.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';

import '../../domain/analytics/support/analytics_fakes.dart';
import '../fake_active_account.dart';

class _Account extends Fake implements Client {
  _Account([this.userID = '@me:example.com']);

  @override
  final String? userID;

  @override
  Future<OpenIdCredentials> requestOpenIdToken(
    String userId,
    Map<String, Object?> body,
  ) async => OpenIdCredentials(
    accessToken: userId,
    expiresIn: 3600,
    matrixServerName: 'example.com',
    tokenType: 'Bearer',
  );

  @override
  bool isLogged() => false;

  @override
  Uri? homeserver = Uri.parse('https://matrix.example.com');

  @override
  final http.Client httpClient = MockClient(
    (_) async => http.Response(
      jsonEncode({
        'm.homeserver': {'base_url': 'https://matrix.example.com'},
        'app.twake.chat': {
          'side_service': {'base_url': 'https://side.example.com'},
        },
      }),
      200,
    ),
  );

  @override
  final Map<String, BasicEvent> accountData = {};

  @override
  Future<void>? get accountDataLoading => Future.value();

  @override
  final onSync = CachedStreamController<SyncUpdate>();

  void says({required bool granted, String at = '2026-12-10T09:00:00.000Z'}) =>
      accountData[analyticsConsentAccountDataType] = BasicEvent(
        type: analyticsConsentAccountDataType,
        content: {'granted': granted, 'at': at},
      );

  void syncs(String type) => onSync.add(
    SyncUpdate(
      nextBatch: 'b',
      accountData: [BasicEvent(type: type, content: const {})],
    ),
  );
}

/// Every connection goes to the plain [server] on this machine, whatever the
/// host: the app believes it talks to the https side service.
class _ToLocalServer extends HttpOverrides {
  _ToLocalServer(this.server);

  final HttpServer server;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (_, _, _) =>
            Socket.startConnect(server.address, server.port);
}

void main() {
  late _Account account;
  late ProviderContainer container;
  late FakeDeviceStore device;

  Future<AnalyticsService> serviceOf() async {
    final service = await container.read(analyticsServiceProvider.future);
    return service!;
  }

  setUp(() {
    account = _Account()..says(granted: true);
    device = FakeDeviceStore();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        ...activeAccountOverrides(account),
        analyticsDeviceStoreProvider.overrideWithValue(device),
      ],
    );
  });

  test('the answer already in the account data is the one in effect', () async {
    expect((await serviceOf()).granted, isTrue);
  });

  test('a no coming from another device with the sync is applied', () async {
    final service = await serviceOf();
    expect(service.granted, isTrue);

    account
      ..says(granted: false)
      ..syncs(analyticsConsentAccountDataType);
    await pumpEventQueue();

    expect(service.granted, isFalse);
    expect(service.needsAsking, isFalse);
  });

  test('the switch follows a change made on another device', () async {
    await container.read(analyticsConsentControllerProvider.future);

    account
      ..says(granted: false)
      ..syncs(analyticsConsentAccountDataType);
    await pumpEventQueue();

    expect(
      (await container.read(analyticsConsentControllerProvider.future)).granted,
      isFalse,
    );
  });

  test('another account data type does not read the consent again', () async {
    final service = await serviceOf();

    account
      ..says(granted: false)
      ..syncs('m.push_rules');
    await pumpEventQueue();

    expect(service.granted, isTrue);
  });

  test('a yes synced while the service starts is applied once built', () async {
    account.says(granted: false);
    device.forgetGate = Completer(); // start() waits for the visit deletion
    final building = container.read(analyticsServiceProvider.future);
    await pumpEventQueue();

    account
      ..says(granted: true, at: '2026-12-10T09:01:00.000Z')
      ..syncs(analyticsConsentAccountDataType);
    await pumpEventQueue();
    device.forgetGate!.complete();
    final service = (await building)!;
    await pumpEventQueue();

    expect(service.granted, isTrue);
  });

  test('two accounts of one device never send the same visit', () async {
    SharedPreferences.setMockInitialValues({});
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final visits = <String, Set<Object?>>{};
    server.listen((request) async {
      final body = jsonDecode(await utf8.decodeStream(request)) as Map;
      final token = request.headers.value('authorization')!;
      visits.putIfAbsent(token, () => {}).add(body['visit']);
      await request.response.close();
    });
    final previous = HttpOverrides.current;
    HttpOverrides.global = _ToLocalServer(server);
    addTearDown(() => HttpOverrides.global = previous);
    final phone = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: activeAccountOverridesFollowing(),
    );

    for (final userId in ['@alice:example.com', '@bob:example.com']) {
      phone
          .read(fakeActiveAccountProvider.notifier)
          .set(_Account(userId)..says(granted: true));
      final service = (await phone.read(analyticsServiceProvider.future))!;
      service.track('event');
      await service.flush();
    }

    final alice = visits['Bearer @alice:example.com'];
    final bob = visits['Bearer @bob:example.com'];
    expect(alice, hasLength(1));
    expect(bob, hasLength(1));
    expect(bob!.single, isNot(alice!.single));
  });
}
