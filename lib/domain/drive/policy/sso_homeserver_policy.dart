import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';

/// Whether a homeserver logs in with the id token of the Twake SSO: only the
/// homeserver of the person's domain, `https://matrix.<domain>`, does. The
/// domain comes from the token the SSO gave back.
class SsoHomeserverPolicy {
  const SsoHomeserverPolicy();

  static const _prefix = 'matrix.';

  // Two labels at least: a bare top-level domain is nobody's domain.
  static final _domain = RegExp(
    r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$',
  );

  /// Whether [homeserver] can log in with an id token at all, before the
  /// sign-in at the SSO says whose domain it is.
  bool mayTake(Uri? homeserver) => _domainServedBy(homeserver) != null;

  bool takes(Uri? homeserver, DriveIdToken token) {
    final domain = _domainServedBy(homeserver);
    return domain != null && domain == _domainOf(token);
  }

  /// The domain of `https://matrix.<domain>` on its default port, else null.
  String? _domainServedBy(Uri? homeserver) {
    if (homeserver == null || !_isPlainHttps(homeserver)) return null;
    final host = homeserver.host.toLowerCase();
    if (!host.startsWith(_prefix)) return null;
    return _asDomain(host.substring(_prefix.length));
  }

  bool _isPlainHttps(Uri url) =>
      url.isScheme('https') && !url.hasPort && url.userInfo.isEmpty;

  /// The domain of the addresses of the token, `email` and `sub`, when they
  /// agree; the parent of `workplaceFqdn` only when the token has neither. A
  /// `sub` with no `@` is a user id, not an address.
  String? _domainOf(DriveIdToken token) {
    final subject = token.subject;
    final addresses = [
      ?token.email,
      if (subject != null && subject.contains('@')) subject,
    ];
    if (addresses.isEmpty) return _parentOf(token.workplaceFqdn);
    // An address with no `@` or two has no domain: '' is never a domain.
    final domains = addresses
        .map((address) => address.split('@'))
        .map((parts) => parts.length == 2 ? parts.last.toLowerCase() : '')
        .toSet();
    return domains.length == 1 ? _asDomain(domains.single) : null;
  }

  String? _parentOf(String? host) {
    final dot = host?.indexOf('.') ?? -1;
    return dot < 0 ? null : _asDomain(host!.substring(dot + 1));
  }

  String? _asDomain(String text) {
    final domain = text.toLowerCase();
    return _domain.hasMatch(domain) ? domain : null;
  }
}
