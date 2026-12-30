import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:twake_chat/data/assistant/datasources_impl/side_service_locator.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';

void main() {
  testWidgets('gives up on a well-known that never answers', (tester) async {
    final locator = SideServiceLocator(
      MockClient((_) => Completer<http.Response>().future),
    );
    Object? failure;
    unawaited(
      locator
          .locate(userId: '@bob:example.com', homeserver: null)
          .then<void>((_) {}, onError: (Object error) => failure = error),
    );

    await tester.pump(const Duration(seconds: 11));

    expect(failure, isA<AssistantUnavailable>());
  });

  for (final (reason, status, outcome) in [
    ('is missing', 404, completion(isNull)),
    ('fails', 500, throwsA(isA<AssistantUnavailable>())),
  ]) {
    test(
      'never asks an http homeserver when the server name $reason',
      () async {
        final asked = <Uri>[];
        final locator = SideServiceLocator(
          MockClient((request) async {
            asked.add(request.url);
            return request.url.isScheme('https')
                ? http.Response('', status)
                : http.Response(
                    '{"app.twake.chat": {"side_service": '
                    '{"base_url": "https://side.example.org"}}}',
                    200,
                  );
          }),
        );

        await expectLater(
          locator.locate(
            userId: '@bob:example.com',
            homeserver: Uri.parse('http://matrix.example.com'),
          ),
          outcome,
        );
        expect(asked, [
          Uri.parse('https://example.com/.well-known/matrix/client'),
        ]);
      },
    );
  }
}
