import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/rate_limit_delay_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/twake_client.dart';

import '../../fake_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<MatrixException> refusedWrite(
    String body, {
    String? header,
    int status = 429,
  }) async {
    final client =
        TwakeClient(
            'testclient',
            database: MockDatabase(),
            httpClient: http_testing.MockClient(
              (_) async => http.Response(
                body,
                status,
                headers: {'retry-after': ?header},
              ),
            ),
          )
          ..baseUri = Uri.parse('https://example.org')
          ..bearerToken = 'token';
    try {
      await client.setAccountData('@me:example.org', 'type', const {});
    } on MatrixException catch (exception) {
      return exception;
    }
    throw StateError('The write was accepted');
  }

  const limited = '{"errcode":"M_LIMIT_EXCEEDED"}';
  const limitedMs = '{"errcode":"M_LIMIT_EXCEEDED","retry_after_ms":2500}';

  for (final (name, body, header, delay) in [
    ('the header', limited, '7', const Duration(seconds: 7)),
    ('the header first', limitedMs, '7', const Duration(seconds: 7)),
    ('the body', limitedMs, null, const Duration(milliseconds: 2500)),
    (
      'the body, for no number',
      limitedMs,
      'x',
      const Duration(milliseconds: 2500),
    ),
    ('nothing', limited, null, null),
    ('nothing, for a negative wait', limited, '-1', null),
  ]) {
    test('the delay of a rate limited write comes from $name', () async {
      final exception = await refusedWrite(body, header: header);

      expect(exception.rateLimitDelay, delay);
    });
  }

  test('another refusal has no delay and stays as the SDK built it', () async {
    final exception = await refusedWrite(
      '{"errcode":"M_FORBIDDEN"}',
      header: '7',
      status: 403,
    );

    expect(exception.rateLimitDelay, isNull);
    expect(exception.response, isNull);
  });
}
