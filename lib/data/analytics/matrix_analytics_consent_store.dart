import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/analytics/analytics_consent.dart';
import 'package:twake_chat/domain/analytics/analytics_consent_store.dart';

const String analyticsConsentAccountDataType =
    'app.twake.chat.analytics_consent';

class MatrixAnalyticsConsentStore implements AnalyticsConsentStore {
  const MatrixAnalyticsConsentStore(this._client);

  final Client _client;

  static final _unsyncedNo = Expando<AnalyticsConsent>();

  @override
  Future<AnalyticsConsent?> read() async {
    await _client.accountDataLoading;
    final synced = _readSynced();
    final no = _unsyncedNo[_client];
    if (no == null) return synced;
    if (synced == null || synced.at.isBefore(no.at)) return no;
    _unsyncedNo[_client] = null;
    return synced;
  }

  AnalyticsConsent? _readSynced() {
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
  Future<void> write(AnalyticsConsent consent) async {
    final previousNo = _unsyncedNo[_client];
    if (!consent.granted) _unsyncedNo[_client] = consent;
    try {
      await _client.setAccountData(
        _client.userID!,
        analyticsConsentAccountDataType,
        {
          'granted': consent.granted,
          'at': consent.at.toUtc().toIso8601String(),
        },
      );
    } catch (_) {
      _replaceNo(consent, previousNo);
      rethrow;
    }
    if (consent.granted) _replaceNo(previousNo, null);
  }

  void _replaceNo(AnalyticsConsent? from, AnalyticsConsent? to) {
    if (identical(_unsyncedNo[_client], from)) _unsyncedNo[_client] = to;
  }
}
