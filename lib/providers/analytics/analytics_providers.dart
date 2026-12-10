import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/analytics/analytics_endpoint.dart';
import 'package:twake_chat/data/analytics/http_analytics_sender.dart';
import 'package:twake_chat/data/analytics/matrix_analytics_consent_store.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';
import 'package:twake_chat/domain/analytics/analytics_service.dart';
import 'package:twake_chat/domain/analytics/analytics_tracker.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_well_known_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';

part 'analytics_providers.g.dart';

/// `ios`, `android`, `macos`, `windows`, `linux` or `web`.
String analyticsOs() =>
    kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();

/// The measurement of the active account; null without one. Without a side
/// service in the well-known it has no sender: nothing is asked or sent.
@Riverpod(keepAlive: true)
Future<AnalyticsService?> analyticsService(Ref ref) async {
  final client = ref.watch(activeMatrixClientProvider);
  final userId = client?.userID;
  if (client == null || userId == null) return null;
  final wellKnown = await client.getWellKnownOrFallback();
  final baseUrl = analyticsBaseUrl(wellKnown?.additionalProperties ?? {});
  final os = analyticsOs();
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
  final service = AnalyticsService(
    consent: MatrixAnalyticsConsentStore(client),
    sender: baseUrl == null
        ? null
        : HttpAnalyticsSender(
            dio: dio,
            baseUrl: baseUrl,
            tokens: OpenIdTokenCache(
              request: () => client.requestOpenIdToken(userId, {}),
            ),
            version: await PlatformInfos.getVersion(),
            os: os,
          ),
  );
  await service.start();
  // The answer of another device comes with the sync; a no drops the queue.
  final changes = client.onSync.stream
      .where(
        (update) =>
            update.accountData?.any(
              (data) => data.type == analyticsConsentAccountDataType,
            ) ??
            false,
      )
      .listen((_) async {
        await service.start();
        if (ref.mounted) ref.invalidate(analyticsConsentControllerProvider);
      });
  ref.onDispose(() {
    unawaited(changes.cancel());
    unawaited(service.flush());
    dio.close();
  });
  return service;
}

@Riverpod(keepAlive: true)
AnalyticsTracker analyticsTracker(Ref ref) =>
    ref.watch(analyticsServiceProvider).value ?? const NoAnalyticsTracker();

typedef AnalyticsConsentStatus = ({
  bool available,
  bool granted,
  bool needsAsking,
});

/// What the screens need of the consent: whether the measurement exists, is
/// on, and is still to be asked.
@Riverpod(keepAlive: true)
class AnalyticsConsentController extends _$AnalyticsConsentController {
  @override
  Future<AnalyticsConsentStatus> build() async {
    final service = await ref.watch(analyticsServiceProvider.future);
    return (
      available: service?.sender != null,
      granted: service?.granted ?? false,
      needsAsking: service?.needsAsking ?? false,
    );
  }

  Future<void> answer({required bool granted}) async {
    final service = await ref.read(analyticsServiceProvider.future);
    await service?.answer(granted: granted);
    ref.invalidateSelf();
  }

  /// Reads the consent again (the first sync may have brought it), then says
  /// whether the user is still to be asked.
  Future<bool> needsAsking() async {
    final service = await ref.read(analyticsServiceProvider.future);
    await service?.start();
    ref.invalidateSelf();
    return service?.needsAsking ?? false;
  }

  /// Once per launch, if the user said yes.
  void reportSettingsSnapshot({required String language}) {
    final service = ref.read(analyticsServiceProvider).value;
    service?.trackSettingsSnapshot(
      ref.read(displayPreferencesProvider),
      os: analyticsOs(),
      language: language,
    );
  }
}
