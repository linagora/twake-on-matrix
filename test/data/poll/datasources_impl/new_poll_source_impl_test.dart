import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/data/poll/datasources_impl/new_poll_source_impl.dart';
import 'package:twake_chat/data/poll/models/poll_event_writer.dart';
import 'package:twake_chat/domain/poll/entities/new_poll.dart';
import 'package:twake_chat/domain/poll/exceptions/poll_exception.dart';

import '../../../domain/usecase/room/send_text_message_interactor_test.mocks.dart';

const _roomId = '!room:example.com';
const _newPoll = NewPoll(question: 'Q', options: ['A', 'B'], maxSelections: 1);

void main() {
  late MockClient client;
  late MockRoom room;
  late NewPollSourceImpl source;

  setUp(() {
    client = MockClient();
    room = MockRoom();
    when(client.getRoomById(_roomId)).thenReturn(room);
    source = NewPollSourceImpl(
      client,
      writer: PollEventWriter(newOptionId: () => 'id'),
    );
  });

  test('sends the poll start into the room', () async {
    when(
      room.sendEvent(any, type: anyNamed('type')),
    ).thenAnswer((_) async => r'$poll');
    await source.startPoll(_roomId, _newPoll);
    verify(
      room.sendEvent(
        PollEventWriter(newOptionId: () => 'id').start(_newPoll),
        type: PollEventContent.startType,
      ),
    ).called(1);
  });

  test('throws PollStartFailed when the event is not sent', () async {
    when(
      room.sendEvent(any, type: anyNamed('type')),
    ).thenAnswer((_) async => null);
    await expectLater(
      source.startPoll(_roomId, _newPoll),
      throwsA(isA<PollStartFailed>()),
    );
  });

  test('throws PollStartFailed when the room is unknown', () async {
    await expectLater(
      source.startPoll('!other:example.com', _newPoll),
      throwsA(isA<PollStartFailed>()),
    );
  });
}
