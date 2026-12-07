import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/repository/media/media_repository.provider.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview.dart';
import 'package:twake_chat/widgets/twake_components/twake_preview_link/twake_link_preview_item.dart';

import '../../domain/preview_url/fake_media_repository.dart';
import '../../fake_client.dart';

void main() {
  const body = 'see https://example.com';
  late Client client;
  late FakeMediaRepository repository;

  setUpAll(() async {
    client = await getClient();
  });

  setUp(() => repository = FakeMediaRepository());

  Room room({required bool encrypted}) {
    final room = Room(id: '!room:example.org', client: client);
    if (encrypted) {
      room.setState(
        StrippedStateEvent(
          type: EventTypes.Encryption,
          content: {'algorithm': AlgorithmTypes.megolmV1AesSha2},
          senderId: '@alice:example.org',
          stateKey: '',
        ),
      );
    }
    return room;
  }

  Future<void> pumpPreview(WidgetTester tester, Room room) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: ProviderContainer.test(
          retry: (_, _) => null,
          overrides: [mediaRepositoryProvider.overrideWithValue(repository)],
        ),
        child: MaterialApp(
          theme: ThemeData(extensions: [LinagoraTextThemeExtension.material()]),
          home: Scaffold(
            body: TwakeLinkPreview(
              event: Event(
                content: {'body': body, 'msgtype': MessageTypes.Text},
                type: EventTypes.Message,
                eventId: r'$link',
                senderId: '@bob:example.org',
                originServerTs: DateTime.fromMillisecondsSinceEpoch(0),
                room: room,
              ),
              localizedBody: body,
              ownMessage: false,
              fontSize: 14,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('fetches and shows the preview in an unencrypted room', (
    tester,
  ) async {
    await pumpPreview(tester, room(encrypted: false));

    expect(find.byType(TwakeLinkPreviewItem), findsOneWidget);
    expect(repository.calls.single.uri, Uri.parse('https://example.com'));
  });

  testWidgets('never asks the server for a preview in an encrypted room', (
    tester,
  ) async {
    await pumpPreview(tester, room(encrypted: true));

    expect(find.byType(TwakeLinkPreviewItem), findsNothing);
    expect(repository.calls, isEmpty);
  });
}
