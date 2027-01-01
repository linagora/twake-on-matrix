import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/assistant/models/side_service_url.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';

class SideServiceLocator {
  const SideServiceLocator(this._httpClient);

  static const _timeout = Duration(seconds: 10);

  final http.Client _httpClient;

  Future<Uri?> locate({
    required String userId,
    required Uri? homeserver,
  }) async {
    final serverName = userId.domain;
    var failed = false;
    for (final origin in [
      if (serverName != null) Uri.parse('https://$serverName'),
      // Whoever can alter a plaintext answer could name their own service.
      if (homeserver != null && homeserver.isScheme('https')) homeserver,
    ]) {
      try {
        final url = await _serviceUrlAt(origin);
        if (url != null) return url;
      } on Exception {
        Logs().w('SideServiceLocator: a well-known could not be read');
        failed = true;
      }
    }
    if (failed) throw const AssistantUnavailable();
    return null;
  }

  Future<Uri?> _serviceUrlAt(Uri origin) async {
    final response = await _httpClient
        .get(origin.resolve('/.well-known/matrix/client'))
        .timeout(_timeout);
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) {
      throw const AssistantUnavailable();
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return body is Map<String, Object?> ? sideServiceUrlOf(body) : null;
  }
}
