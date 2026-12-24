import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/datasource_impl/new_group/new_group_datasource_impl.dart';
import 'package:twake_chat/domain/exception/spaces/space_exception.dart';
import 'package:twake_chat/domain/model/room/create_new_group_chat_request.dart';

import 'new_group_datasource_impl_test.mocks.dart';

void main() {
  const roomId = '!room:example.com';
  const request = CreateNewGroupChatRequest(
    groupName: 'Dev',
    parentSpaceId: '!space:other.org',
  );
  late MockClient client;
  late List<String> steps;
  late NewGroupDatasourceImpl datasource;

  setUp(() {
    steps = [];
    client = MockClient();
    when(client.userID).thenReturn('@me:own.org');
    when(
      client.createGroupChat(
        groupName: anyNamed('groupName'),
        enableEncryption: anyNamed('enableEncryption'),
        preset: anyNamed('preset'),
        initialState: anyNamed('initialState'),
        visibility: anyNamed('visibility'),
        federated: anyNamed('federated'),
        powerLevelContentOverride: anyNamed('powerLevelContentOverride'),
      ),
    ).thenAnswer((_) async => roomId);
    when(client.setRoomStateWithKey(any, any, any, any)).thenThrow(
      MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': 'no'}),
    );
    when(client.leaveRoom(roomId)).thenAnswer((_) async => steps.add('left'));
    when(
      client.forgetRoom(roomId),
    ).thenAnswer((_) async => steps.add('forgotten'));
    datasource = NewGroupDatasourceImpl(
      client,
      onForgotten: (reporter, id) async =>
          steps.add('reported $id for ${reporter.userID}'),
    );
  });

  test('createGroup_whenSpaceRefuses_reportsTheRoomOnceForgotten', () async {
    await expectLater(
      datasource.createGroup(request),
      throwsA(isA<SpaceForbiddenException>()),
    );
    expect(steps, ['left', 'forgotten', 'reported $roomId for @me:own.org']);
  });

  test('createGroup_whenTheLeaveFails_reportsNothing', () async {
    when(
      client.leaveRoom(roomId),
    ).thenThrow(MatrixException.fromJson({'errcode': 'M_UNKNOWN'}));

    await expectLater(
      datasource.createGroup(request),
      throwsA(isA<SpaceForbiddenException>()),
    );
    expect(steps, isEmpty);
  });
}
