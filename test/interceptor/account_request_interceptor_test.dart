import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/network/interceptor/account_request_interceptor.dart';
import 'package:twake_chat/data/network/interceptor/authorization_interceptor.dart';
import 'package:twake_chat/data/network/interceptor/dynamic_url_interceptor.dart';

void main() {
  test('a switch while a request leaves never mixes two accounts', () async {
    // Dio runs each interceptor in its own turn of the event loop: the switch
    // lands in each of them.
    for (var delay = 0; delay < 6; delay++) {
      final server = DynamicUrlInterceptors()..changeBaseUrl('https://tom.a');
      final authorization = AuthorizationInterceptor()..accessToken = 'a';
      Future<void> switchAfter(int turns) async {
        for (var i = 0; i < turns; i++) {
          await Future<void>.delayed(Duration.zero);
        }
        server.changeBaseUrl('https://tom.b');
        authorization.accessToken = 'b';
      }

      late RequestOptions sent;
      final dio = Dio()
        ..interceptors.addAll([
          InterceptorsWrapper(
            onRequest: (options, handler) {
              unawaited(switchAfter(delay));
              handler.next(options);
            },
          ),
          AccountRequestInterceptor(
            server: server,
            authorization: authorization,
          ),
          InterceptorsWrapper(
            onRequest: (options, handler) {
              sent = options;
              handler.resolve(Response(requestOptions: options));
            },
          ),
        ]);

      await dio.get<void>('/user_info');

      expect(
        (sent.uri.host, sent.headers[HttpHeaders.authorizationHeader]),
        anyOf(('tom.a', 'Bearer a'), ('tom.b', 'Bearer b')),
        reason: 'switch after $delay turns',
      );
    }
  });
}
