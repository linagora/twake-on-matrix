import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/direct_chat/datasources_impl/direct_chat_datasource_impl.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/create_direct_chat_exception.dart';

import 'direct_chat_datasource_forget_report_test.mocks.dart';

@GenerateNiceMocks([MockSpec<Client>()])
void main() {
  const createdRoomId = '!new:server';

  test('reports the room it cleaned up once it is forgotten', () async {
    final steps = <String>[];
    final client = MockClient();
    when(
      client.createRoom(
        invite: anyNamed('invite'),
        isDirect: anyNamed('isDirect'),
        preset: anyNamed('preset'),
        creationContent: anyNamed('creationContent'),
      ),
    ).thenAnswer((_) async => createdRoomId);
    when(
      client.waitForRoomInSync(any, join: anyNamed('join')),
    ).thenAnswer((_) => Future.error(Exception('sync timeout')));
    when(
      client.forgetRoom(any),
    ).thenAnswer((_) async => steps.add('forgotten'));
    final datasource = DirectChatDatasourceImpl(
      client,
      onForgotten: (_, roomId) async => steps.add('reported $roomId'),
    );

    await expectLater(
      datasource.createDirectChat(contactMxId: '@alice:server'),
      throwsA(isA<CreateDirectChatFailedException>()),
    );
    expect(steps, ['forgotten', 'reported $createdRoomId']);
  });
}
