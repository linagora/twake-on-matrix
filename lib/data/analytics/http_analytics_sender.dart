import 'dart:io';

import 'package:dio/dio.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/gif/datasources_impl/openid_token_cache.dart';
import 'package:twake_chat/domain/analytics/analytics_event.dart';
import 'package:twake_chat/domain/analytics/analytics_sender.dart';

/// `POST {side service}/analytics/events` with a Matrix OpenID token.
class HttpAnalyticsSender implements AnalyticsSender {
  HttpAnalyticsSender({
    required Dio dio,
    required Uri baseUrl,
    required OpenIdTokenCache tokens,
    required String version,
    required String os,
  }) : _dio = dio,
       _url = baseUrl.replace(
         path:
             '${baseUrl.path.replaceAll(RegExp(r'/+$'), '')}/analytics/events',
       ),
       _tokens = tokens,
       _version = version,
       _platform = _platformOf(os);

  final Dio _dio;
  final Uri _url;
  final OpenIdTokenCache _tokens;
  final String _version;
  final String _platform;

  // The bridge accepts web, desktop and mobile only.
  static String _platformOf(String os) => switch (os) {
    'ios' || 'android' => 'mobile',
    'web' => 'web',
    _ => 'desktop',
  };

  @override
  Future<void> send(
    List<AnalyticsEvent> events, {
    required String visit,
    required bool Function() isStillAllowed,
  }) async {
    try {
      final token = await _tokens.token();
      if (!isStillAllowed()) return;
      final response = await _dio.postUri<void>(
        _url,
        data: {
          'app': 'twake-chat',
          'version': _version,
          'visit': visit,
          'platform': _platform,
          'events': [
            for (final event in events)
              {
                'name': event.name,
                'properties': event.properties,
                'at': event.at.toUtc().toIso8601String(),
              },
          ],
        },
        options: Options(
          headers: {
            'Authorization': 'Bearer ${token.accessToken}',
            'x-matrix-server-name': token.matrixServerName,
          },
          validateStatus: (_) => true,
        ),
      );
      // The batch is lost like any other; the next one asks for a new token.
      if (response.statusCode == HttpStatus.unauthorized) {
        _tokens.invalidate(token);
      }
    } catch (exception, stackTrace) {
      Logs().w('HttpAnalyticsSender::send', exception, stackTrace);
    }
  }
}
