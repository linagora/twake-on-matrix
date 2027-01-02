import 'package:dio/dio.dart';
import 'package:twake_chat/data/network/interceptor/authorization_interceptor.dart';
import 'package:twake_chat/data/network/interceptor/dynamic_url_interceptor.dart';

/// Gives a request the server and the token of the account in one step. Dio
/// leaves a gap between two interceptors: an account switch there would send
/// the token of one account to the server of the other.
class AccountRequestInterceptor extends Interceptor {
  AccountRequestInterceptor({
    required this.server,
    required this.authorization,
  });

  final DynamicUrlInterceptors server;
  final AuthorizationInterceptor authorization;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    server.applyTo(options);
    authorization.applyTo(options);
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) =>
      authorization.onError(err, handler);
}
