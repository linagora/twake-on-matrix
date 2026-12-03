import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/timeline_jump/datasources_impl/timeline_jump_datasource_impl.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_hit.dart';
import 'package:twake_chat/domain/timeline_jump/exceptions/timeline_jump_exception.dart';

import 'timeline_jump_datasource_impl_test.mocks.dart';

@GenerateNiceMocks([MockSpec<Client>()])
void main() {
  const roomId = '!room:hs';
  final from = DateTime.fromMillisecondsSinceEpoch(1700000000000);
  late MockClient client;

  setUp(() => client = MockClient());

  Future<TimelineJumpHit> findFrom(Client? client) =>
      TimelineJumpDatasourceImpl(
        client,
      ).findFirstEventFrom(roomId: roomId, from: from);

  MatrixException matrixError(String errcode) =>
      MatrixException.fromJson({'errcode': errcode});

  group('TimelineJumpDatasourceImpl.findFirstEventFrom', () {
    test(
      'whenTheServerFindsAnEvent_asksForwardFromTheTimeAndReturnsItsIdAndTime',
      () async {
        when(client.getEventByTimestamp(any, any, any)).thenAnswer(
          (_) async => GetEventByTimestampResponse(
            eventId: r'$found',
            originServerTs: 1700000000001,
          ),
        );

        final hit = await findFrom(client);

        expect(
          hit,
          TimelineJumpHit(
            eventId: r'$found',
            originServerTs: DateTime.fromMillisecondsSinceEpoch(1700000000001),
          ),
        );
        verify(
          client.getEventByTimestamp(roomId, 1700000000000, Direction.f),
        ).called(1);
      },
    );

    test('whenTheServerAnswersNotFound_throwsNoEvent', () {
      when(
        client.getEventByTimestamp(any, any, any),
      ).thenThrow(matrixError('M_NOT_FOUND'));

      expect(
        findFrom(client),
        throwsA(
          isA<TimelineJumpNoEventException>().having(
            (exception) => exception.roomId,
            'roomId',
            roomId,
          ),
        ),
      );
    });

    test('whenTheServerAnswersAnotherError_throwsFailedWithTheCause', () {
      final error = matrixError('M_FORBIDDEN');
      when(client.getEventByTimestamp(any, any, any)).thenThrow(error);

      expect(
        findFrom(client),
        throwsA(
          isA<TimelineJumpFailedException>().having(
            (exception) => exception.cause,
            'cause',
            error,
          ),
        ),
      );
    });

    test('whenTheRequestFails_throwsFailed', () {
      when(
        client.getEventByTimestamp(any, any, any),
      ).thenThrow(Exception('offline'));

      expect(findFrom(client), throwsA(isA<TimelineJumpFailedException>()));
    });

    test('withoutASignedInAccount_throwsNoClient', () {
      expect(findFrom(null), throwsA(isA<TimelineJumpNoClientException>()));
    });
  });
}
