import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:twake_chat/data/analytics/matrix_analytics_consent_store.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';

import '../../domain/analytics/support/analytics_fakes.dart';
import '../fake_active_account.dart';

class _Account extends Fake implements Client {
  @override
  final String? userID = '@me:example.com';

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

  void says({required bool granted}) =>
      accountData[analyticsConsentAccountDataType] = BasicEvent(
        type: analyticsConsentAccountDataType,
        content: {'granted': granted, 'at': '2026-12-10T09:00:00.000Z'},
      );

  void syncs(String type) => onSync.add(
    SyncUpdate(
      nextBatch: 'b',
      accountData: [BasicEvent(type: type, content: const {})],
    ),
  );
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
      ..says(granted: true)
      ..syncs(analyticsConsentAccountDataType);
    await pumpEventQueue();
    device.forgetGate!.complete();
    final service = (await building)!;
    await pumpEventQueue();

    expect(service.granted, isTrue);
  });
}
