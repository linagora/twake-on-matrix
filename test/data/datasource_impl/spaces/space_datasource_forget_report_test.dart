import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/assistant_consent/models/room_assistant_consent_reader.dart';
import 'package:twake_chat/data/datasource_impl/spaces/space_datasource_impl.dart';
import 'package:twake_chat/domain/exception/spaces/space_exception.dart';
import 'package:twake_chat/domain/spaces/new_space.dart';

import 'space_datasource_impl_test.mocks.dart';

const _newRoomId = '!new:own.org';
const _subspace = NewSpace(name: 'Sub', parentSpaceId: '!space:other.org');

class _Harness {
  late MockClient client;
  late List<String> steps;
  late SpaceDatasourceImpl datasource;

  void prepare() {
    steps = [];
    client = MockClient();
    when(client.userID).thenReturn('@me:own.org');
    when(client.getRoomById(_newRoomId)).thenReturn(MockRoom());
    when(
      client.createRoom(
        name: anyNamed('name'),
        topic: anyNamed('topic'),
        preset: anyNamed('preset'),
        visibility: anyNamed('visibility'),
        creationContent: anyNamed('creationContent'),
        powerLevelContentOverride: anyNamed('powerLevelContentOverride'),
        initialState: anyNamed('initialState'),
      ),
    ).thenAnswer((_) async => _newRoomId);
    when(
      client.leaveRoom(_newRoomId),
    ).thenAnswer((_) async => steps.add('left'));
    when(
      client.forgetRoom(_newRoomId),
    ).thenAnswer((_) async => steps.add('forgotten'));
    datasource = SpaceDatasourceImpl(
      client,
      threadUnread: null,
      assistantConsent: const RoomAssistantConsentReader(),
      onForgotten: (reporter, id) async =>
          steps.add('reported $id for ${reporter.userID}'),
    );
  }

  void refuseTheListing() =>
      when(client.setRoomStateWithKey(any, any, any, any)).thenThrow(
        MatrixException.fromJson({'errcode': 'M_FORBIDDEN', 'error': 'no'}),
      );

  Future<void> refusedRoomIsReportedOnceForgotten() async {
    refuseTheListing();

    await expectLater(
      datasource.createSpace(_subspace),
      throwsA(isA<SpaceForbiddenException>()),
    );
    expect(steps, [
      'left',
      'forgotten',
      'reported $_newRoomId for @me:own.org',
    ]);
  }

  Future<void> failedForgetReportsNothing() async {
    refuseTheListing();
    when(
      client.forgetRoom(_newRoomId),
    ).thenThrow(MatrixException.fromJson({'errcode': 'M_UNKNOWN'}));

    await expectLater(
      datasource.createSpace(_subspace),
      throwsA(isA<SpaceForbiddenException>()),
    );
    expect(steps, ['left']);
  }

  Future<void> otherListingFailureReportsNothing() async {
    when(
      client.setRoomStateWithKey(any, any, any, any),
    ).thenThrow(MatrixException.fromJson({'errcode': 'M_UNKNOWN'}));

    await datasource.createSpace(_subspace);

    expect(steps, isEmpty);
  }

  Future<void> failedReportStillSaysTheSpaceRefused() async {
    refuseTheListing();
    final failingReport = SpaceDatasourceImpl(
      client,
      threadUnread: null,
      assistantConsent: const RoomAssistantConsentReader(),
      onForgotten: (_, _) async => throw Exception('report failed'),
    );

    await expectLater(
      failingReport.createSpace(_subspace),
      throwsA(isA<SpaceForbiddenException>()),
    );
  }

  Future<void> listedRoomReportsNothing() async {
    await datasource.createSpace(_subspace);

    expect(steps, isEmpty);
  }
}

void main() {
  final harness = _Harness();
  setUp(harness.prepare);
  test(
    'createSpace_whenSpaceRefuses_reportsTheRoomOnceForgotten',
    harness.refusedRoomIsReportedOnceForgotten,
  );
  test(
    'createSpace_whenTheForgetFails_reportsNothing',
    harness.failedForgetReportsNothing,
  );
  test(
    'createSpace_whenTheListingFailsOtherwise_reportsNothing',
    harness.otherListingFailureReportsNothing,
  );
  test(
    'createSpace_whenTheReportFails_stillSaysTheSpaceRefused',
    harness.failedReportStillSaysTheSpaceRefused,
  );
  test(
    'createSpace_whenListed_reportsNothing',
    harness.listedRoomReportsNothing,
  );
}
