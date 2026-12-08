import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/forward/models/forward_result.dart';
import 'package:twake_chat/domain/forward/usecases/forward_messages_usecase.dart';
import 'package:twake_chat/domain/repository/forward/forward_repository.dart';

import 'forward_messages_usecase_test.mocks.dart';

@GenerateNiceMocks([MockSpec<ForwardRepository>()])
void main() {
  const firstMessage = {'msgtype': 'm.text', 'body': 'first'};
  const secondMessage = {'msgtype': 'm.text', 'body': 'second'};
  const mark = {'app.twake.chat.forwarded': <String, Object?>{}};
  const firstCopy = {...firstMessage, ...mark};
  const secondCopy = {...secondMessage, ...mark};

  late MockForwardRepository mockRepository;
  late ForwardMessagesUseCase useCase;

  setUp(() {
    mockRepository = MockForwardRepository();
    useCase = ForwardMessagesUseCase(mockRepository);
    when(mockRepository.isJoined(any)).thenReturn(true);
  });

  test('execute_always_sendsEveryMessageToEveryRoomInOrder', () async {
    // Act
    final result = await useCase.execute(
      messages: [firstMessage, secondMessage],
      roomIds: ['!a:example.com', '!b:example.com'],
    );

    // Assert
    verifyInOrder([
      mockRepository.sendMessage(roomId: '!a:example.com', content: firstCopy),
      mockRepository.sendMessage(roomId: '!a:example.com', content: secondCopy),
      mockRepository.sendMessage(roomId: '!b:example.com', content: firstCopy),
      mockRepository.sendMessage(roomId: '!b:example.com', content: secondCopy),
    ]);
    expect(result.successCount, 2);
    expect(result.totalCount, 2);
  });

  test('execute_whenRoomIsNotJoined_skipsItAndCountsItAsFailed', () async {
    // Arrange
    when(mockRepository.isJoined('!left:example.com')).thenReturn(false);

    // Act
    final result = await useCase.execute(
      messages: [firstMessage],
      roomIds: ['!left:example.com', '!b:example.com'],
    );

    // Assert
    verifyNever(
      mockRepository.sendMessage(
        roomId: '!left:example.com',
        content: anyNamed('content'),
      ),
    );
    expect(result.successCount, 1);
    expect(result.totalCount, 2);
  });

  test('execute_whenOneRoomFails_stillSendsToTheOthers', () async {
    // Arrange
    when(
      mockRepository.sendMessage(
        roomId: '!a:example.com',
        content: anyNamed('content'),
      ),
    ).thenThrow(Exception('network'));

    // Act
    final result = await useCase.execute(
      messages: [firstMessage],
      roomIds: ['!a:example.com', '!b:example.com'],
    );

    // Assert
    verify(
      mockRepository.sendMessage(roomId: '!b:example.com', content: firstCopy),
    ).called(1);
    expect(result.successCount, 1);
    expect(result.totalCount, 2);
  });

  test('execute_whenJoinCheckThrows_countsTheRoomAsFailed', () async {
    // Arrange
    when(
      mockRepository.isJoined('!gone:example.com'),
    ).thenThrow(Exception('room not found'));

    // Act
    final result = await useCase.execute(
      messages: [firstMessage],
      roomIds: ['!gone:example.com', '!b:example.com'],
    );

    // Assert
    expect(result.successCount, 1);
    expect(result.totalCount, 2);
  });

  test('execute_whenAnErrorIsThrown_propagatesIt', () async {
    // Arrange
    when(mockRepository.isJoined(any)).thenThrow(StateError('bug'));

    // Act & Assert
    await expectLater(
      useCase.execute(messages: [firstMessage], roomIds: ['!a:example.com']),
      throwsStateError,
    );
  });

  test('execute_whenARoomFailsMidway_countsItAsPartial', () async {
    // Arrange
    when(
      mockRepository.sendMessage(roomId: '!a:example.com', content: secondCopy),
    ).thenThrow(Exception('network'));

    // Act
    final result = await useCase.execute(
      messages: [firstMessage, secondMessage],
      roomIds: ['!a:example.com', '!b:example.com'],
    );

    // Assert
    expect(
      result,
      const ForwardResult(successCount: 1, partialCount: 1, totalCount: 2),
    );
  });

  test('execute_always_marksTheCopyAsForwardedWithoutItsOrigin', () async {
    // Arrange
    const received = {
      ...firstMessage,
      'm.forwarded': {'room_id': '!private:example.com'},
      'com.famedly.app.forwarded': {'sender': '@bob:example.com'},
    };

    // Act
    await useCase.execute(messages: [received], roomIds: ['!a:example.com']);

    // Assert
    final sent = verify(
      mockRepository.sendMessage(
        roomId: '!a:example.com',
        content: captureAnyNamed('content'),
      ),
    ).captured.single;
    expect(sent, firstCopy);
    expect(received.containsKey('app.twake.chat.forwarded'), isFalse);
  });
}
