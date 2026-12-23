import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/utils/client_manager.dart';
import 'package:twake_chat/utils/response_timeout_http_client.dart';

void main() {
  test('the Matrix client gets the response timeout', () {
    expect(ClientManager.createHttpClient(), isA<ResponseTimeoutHttpClient>());
  });
}
