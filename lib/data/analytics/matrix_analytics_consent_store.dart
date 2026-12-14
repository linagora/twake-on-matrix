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

  /// The no written here that the sync has not given back: the account data
  /// still holds the older yes, and an account switch builds a new store.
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

  /// Only when [from] is still the no kept: the store of before an account
  /// switch may end its write after a newer no.
  void _replaceNo(AnalyticsConsent? from, AnalyticsConsent? to) {
    if (identical(_unsyncedNo[_client], from)) _unsyncedNo[_client] = to;
  }
}
