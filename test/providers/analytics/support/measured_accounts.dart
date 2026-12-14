import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';

import '../../../domain/analytics/support/analytics_fakes.dart';
import '../../fake_active_account.dart';

class _Client extends Fake implements Client {
  _Client(this.userID);

  @override
  final String? userID;
}

/// An account with a measurement of its own: [sender] receives what its
/// service sends. Its service is ready once [loading], if set, is completed
/// (or fails with the error it is completed with).
class MeasuredAccount {
  MeasuredAccount(String userId)
    : client = _Client(userId),
      sender = FakeSender() {
    service = AnalyticsService(
      consent: FakeConsentStore(
        AnalyticsConsent(granted: true, at: DateTime.utc(2026, 12, 10)),
      ),
      device: FakeDeviceStore(),
      sender: sender,
    );
  }

  final Client client;
  final FakeSender sender;
  late final AnalyticsService service;
  Completer<void>? loading;

  /// The names of the events this account sent so far.
  Future<List<String>> sentNames() async {
    await service.flush();
    return [
      for (final batch in sender.batches)
        for (final event in batch) event.name,
    ];
  }
}

/// A container where the active account is [first], and the service of the
/// active account is that of its [MeasuredAccount].
ProviderContainer containerOf(
  List<MeasuredAccount> accounts, {
  List<Override> overrides = const [],
}) {
  final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      ...activeAccountOverridesFollowing(),
      ...overrides,
      analyticsServiceProvider.overrideWith((ref) async {
        final active = ref.watch(fakeActiveAccountProvider);
        final account = accounts.firstWhere((a) => a.client == active);
        await account.loading?.future;
        await account.service.start();
        return account.service;
      }),
    ],
  );
  container.read(fakeActiveAccountProvider.notifier).set(accounts.first.client);
  return container;
}

extension SwitchAccount on ProviderContainer {
  void switchTo(MeasuredAccount account) =>
      read(fakeActiveAccountProvider.notifier).set(account.client);
}
