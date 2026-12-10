import 'package:freezed_annotation/freezed_annotation.dart';

part 'analytics_consent_state.freezed.dart';

/// What the screens need of the consent: whether the measurement exists, is
/// on, and is still to be asked.
@freezed
abstract class AnalyticsConsentState with _$AnalyticsConsentState {
  const factory AnalyticsConsentState({
    required bool available,
    required bool granted,
    required bool needsAsking,
  }) = _AnalyticsConsentState;
}
