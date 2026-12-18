import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/delete_group/datasources_impl/delete_group_datasource_impl.dart';

import 'delete_group_datasource_impl_test.mocks.dart';

void main() {
  const roomId = '!room:example.com';
  late MockClient client;
  late MockRoom room;
  late List<String> steps;
  late DeleteGroupDatasourceImpl datasource;

  setUp(() {
    client = MockClient();
    room = MockRoom();
    steps = [];
    when(client.getRoomById(roomId)).thenReturn(room);
    when(room.client).thenReturn(client);
    when(room.leave()).thenAnswer((_) async {});
    datasource = DeleteGroupDatasourceImpl(
      client,
      onForgotten: (_, id) async => steps.add('reported $id'),
    );
  });

  test('leaveAndForget_reportsTheRoomAfterItIsForgotten', () async {
    when(room.forget()).thenAnswer((_) async => steps.add('forgotten'));

    await datasource.leaveAndForget(roomId);

    expect(steps, ['forgotten', 'reported $roomId']);
  });

  test('leaveAndForget_whenForgetFails_reportsNothing', () async {
    when(room.forget()).thenThrow(
      MatrixException.fromJson({'errcode': 'M_UNKNOWN', 'error': 'boom'}),
    );

    await datasource.leaveAndForget(roomId);

    expect(steps, isEmpty);
  });
}
