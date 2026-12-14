import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_consent_store.dart';

const String analyticsConsentAccountDataType =
    'app.twake.chat.analytics_consent';

/// The consent in the account data, `{"granted": bool, "at": ISO string}`: the
/// type the web client writes, so the choice follows the user.
class MatrixAnalyticsConsentStore implements AnalyticsConsentStore {
  const MatrixAnalyticsConsentStore(this._client);

  final Client _client;

  @override
  Future<AnalyticsConsent?> read() async {
    await _client.accountDataLoading;
    final content =
        _client.accountData[analyticsConsentAccountDataType]?.content;
    final granted = content?['granted'];
    if (granted is! bool) return null;
    final at = content?['at'];
    return AnalyticsConsent(
      granted: granted,
      at:
          (at is String ? DateTime.tryParse(at) : null) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  @override
  Stream<void> get changes => _client.onSync.stream.where(
    (update) =>
        update.accountData?.any(
          (data) => data.type == analyticsConsentAccountDataType,
        ) ??
        false,
  );

  @override
  Future<void> write(AnalyticsConsent consent) => _client.setAccountData(
    _client.userID!,
    analyticsConsentAccountDataType,
    {'granted': consent.granted, 'at': consent.at.toUtc().toIso8601String()},
  );
}
