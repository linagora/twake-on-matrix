import 'package:freezed_annotation/freezed_annotation.dart';

part 'analytics_consent_state.freezed.dart';

@freezed
abstract class AnalyticsConsentState with _$AnalyticsConsentState {
  const factory AnalyticsConsentState({
    required bool available,
    required bool granted,
    required bool needsAsking,
  }) = _AnalyticsConsentState;
}
