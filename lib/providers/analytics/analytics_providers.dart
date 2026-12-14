import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/analytics/analytics_endpoint.dart';
import 'package:twake_chat/data/analytics/http_analytics_sender.dart';
import 'package:twake_chat/data/analytics/matrix_analytics_consent_store.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';
import 'package:twake_chat/data/local/analytics/analytics_device_store_impl.dart';
import 'package:twake_chat/domain/analytics/analytics_device_store.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/domain/analytics/analytics_tracker.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/analytics/analytics_consent_state.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:twake_chat/utils/famedlysdk_store.provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_well_known_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';

part 'analytics_providers.g.dart';

/// `ios`, `android`, `macos`, `windows`, `linux` or `web`.
String analyticsOs() =>
    kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();

/// What the device keeps of the measurement: the visit and the last week told.
@Riverpod(keepAlive: true)
AnalyticsDeviceStore analyticsDeviceStore(Ref ref) => AnalyticsDeviceStoreImpl(
  ref.watch(storeProvider),
  userId: ref.watch(activeMatrixClientProvider)?.userID,
);

/// The measurement of the active account; null without one. Without a side
/// service in the well-known it has no sender: nothing is asked or sent.
@Riverpod(keepAlive: true)
Future<AnalyticsService?> analyticsService(Ref ref) async {
  final client = ref.watch(activeMatrixClientProvider);
  final userId = client?.userID;
  if (client == null || userId == null) return null;
  final device = ref.watch(analyticsDeviceStoreProvider);
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
  AnalyticsService? service;
  StreamSubscription<void>? changes;
  // Registered before any await: an account switch during one disposes this
  // provider, and what is built after it is dropped (see the ref.mounted).
  ref.onDispose(() {
    unawaited(changes?.cancel());
    final flushed = service?.flush() ?? Future<void>.value();
    unawaited(flushed.whenComplete(dio.close));
  });
  final wellKnown = await client.getWellKnownOrFallback();
  final version = await PlatformInfos.getVersion();
  if (!ref.mounted) return null;
  final baseUrl = analyticsBaseUrl(wellKnown?.additionalProperties ?? {});
  final consent = MatrixAnalyticsConsentStore(client);
  final built = service = AnalyticsService(
    consent: consent,
    device: device,
    sender: baseUrl == null
        ? null
        : HttpAnalyticsSender(
            dio: dio,
            baseUrl: baseUrl,
            tokens: OpenIdTokenCache(
              request: () => client.requestOpenIdToken(userId, {}),
            ),
            version: version,
            os: analyticsOs(),
          ),
  );
  await built.start();
  if (!ref.mounted) return null;
  // The answer of another device comes with the sync; a no drops the queue.
  changes = consent.changes.listen((_) => unawaited(_readAgain(ref, built)));
  // The stream does not replay: read what was synced while the service started.
  await built.start();
  if (!ref.mounted) return null;
  return built;
}

Future<void> _readAgain(Ref ref, AnalyticsService service) async {
  await service.start();
  if (ref.mounted) ref.read(analyticsConsentRevisionProvider.notifier).bump();
}

/// Counts the consent changes the sync brought: the controller rebuilds on
/// each. It cannot be invalidated from [analyticsService], which it watches.
@Riverpod(keepAlive: true)
class AnalyticsConsentRevision extends _$AnalyticsConsentRevision {
  @override
  int build() => 0;

  void bump() => state++;
}

/// While the service of an account loads, or failed, the provider still holds
/// the one of the account before: it must not be given its events.
@Riverpod(keepAlive: true)
AnalyticsTracker analyticsTracker(Ref ref) {
  final service = ref.watch(analyticsServiceProvider);
  final current = service.isLoading || service.hasError ? null : service.value;
  return current ?? const NoAnalyticsTracker();
}

/// What the screens read of the consent, and how they change it.
@Riverpod(keepAlive: true)
class AnalyticsConsentController extends _$AnalyticsConsentController {
  @override
  Future<AnalyticsConsentState> build() async {
    ref.watch(analyticsConsentRevisionProvider);
    final service = await ref.watch(analyticsServiceProvider.future);
    return AnalyticsConsentState(
      available: service?.sender != null,
      granted: service?.granted ?? false,
      needsAsking: service?.needsAsking ?? false,
    );
  }

  /// Writes the answer; a write that fails throws, and the state goes back to
  /// what is stored. After a yes the settings snapshot is told, if the week
  /// was not. [account] is who answered: once another account is active (a
  /// retry tapped after a switch), the answer is dropped, it is not theirs.
  Future<void> answer({
    required bool granted,
    required String language,
    required String? account,
  }) async {
    final service = await ref.read(analyticsServiceProvider.future);
    if (!ref.mounted) return;
    if (ref.read(activeMatrixClientProvider)?.userID != account) return;
    try {
      await service?.answer(granted: granted);
      if (granted) await reportSettingsSnapshot(language: language);
    } finally {
      if (ref.mounted) ref.invalidateSelf();
    }
  }

  /// Reads the consent again (the first sync may have brought it), then says
  /// whether the user is still to be asked.
  Future<bool> needsAsking() async {
    final service = await ref.read(analyticsServiceProvider.future);
    await service?.start();
    if (!ref.mounted) return false;
    ref.invalidateSelf();
    return service?.needsAsking ?? false;
  }

  /// Once per ISO week and device, if the user said yes, with the choices the
  /// device keeps: never the defaults before they are read.
  Future<void> reportSettingsSnapshot({required String language}) async {
    final service = await ref.read(analyticsServiceProvider.future);
    if (!ref.mounted) return;
    final preferences = await ref.read(
      displayPreferencesControllerProvider.future,
    );
    if (!ref.mounted) return;
    await service?.trackSettingsSnapshot(
      preferences,
      os: analyticsOs(),
      language: language,
    );
  }
}
