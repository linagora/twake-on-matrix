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
}
