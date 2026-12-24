import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/saved_messages_room/datasources_impl/saved_messages_room_datasource_impl.dart';

import 'saved_messages_room_datasource_impl_test.mocks.dart';

void main() {
  const roomId = '!saved:server';

  test('discardRoom_reportsTheRoomOnceItIsForgotten', () async {
    final steps = <String>[];
    final client = MockClient();
    when(
      client.forgetRoom(roomId),
    ).thenAnswer((_) async => steps.add('forgotten'));
    final datasource = SavedMessagesRoomDatasourceImpl(
      client,
      onForgotten: (_, id) async => steps.add('reported $id'),
    );

    await datasource.discardRoom(roomId);

    expect(steps, ['forgotten', 'reported $roomId']);
  });
}
