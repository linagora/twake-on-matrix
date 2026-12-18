import 'dart:async';

import 'package:matrix/matrix.dart';

class OpenIdTokenCache {
  OpenIdTokenCache({
    required Future<OpenIdCredentials> Function() request,
    DateTime Function()? now,
  }) : _request = request,
       _now = now ?? DateTime.now;

  static const _renewMargin = Duration(minutes: 1);
  static const requestTimeout = Duration(seconds: 15);

  final Future<OpenIdCredentials> Function() _request;
  final DateTime Function() _now;
  _Entry? _entry;

  Future<OpenIdCredentials> token() {
    final entry = _entry;
    if (entry != null && !entry.isExpiredAt(_now())) return entry.credentials;
    final fresh = _Entry(_request().timeout(requestTimeout));
    _entry = fresh;
    unawaited(
      fresh.credentials.then(
        (credentials) {
          fresh.resolved = credentials;
          fresh.expiresAt = _now()
              .add(Duration(seconds: credentials.expiresIn))
              .subtract(_renewMargin);
        },
        onError: (Object _) {
          if (identical(_entry, fresh)) _entry = null;
        },
      ),
    );
    return fresh.credentials;
  }

  void invalidate(OpenIdCredentials refused) {
    final entry = _entry;
    if (entry != null && identical(entry.resolved, refused)) _entry = null;
  }
}

class _Entry {
  _Entry(this.credentials);

  final Future<OpenIdCredentials> credentials;
  OpenIdCredentials? resolved;
  DateTime? expiresAt;

  bool isExpiredAt(DateTime now) {
    final at = expiresAt;
    return at != null && !now.isBefore(at);
  }
}
