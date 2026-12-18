import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:twake_chat/domain/thread/entities/movable_message.dart';
import 'package:twake_chat/domain/thread/exceptions/move_to_thread_exception.dart';
import 'package:twake_chat/domain/thread/policy/move_to_thread_policy.dart';
import 'package:twake_chat/domain/thread/repositories/thread_move_repository.dart';
import 'package:twake_chat/domain/thread/usecases/move_message_to_thread_usecase.dart';

import 'move_message_to_thread_usecase_test.mocks.dart';

@GenerateNiceMocks([MockSpec<ThreadMoveRepository>()])
void main() {
  const roomId = '!room:example.com';
  const eventId = r'$reply';
  const quotedEventId = r'$quoted';
  const threadRootId = r'$root';
  const content = <String, Object?>{'msgtype': 'm.text', 'body': 'hello'};
  const message = MovableMessage(
    roomId: roomId,
    eventId: eventId,
    quotedEventId: quotedEventId,
    traits: MoveToThreadPolicy.requiredTraits,
  );

  late MockThreadMoveRepository repository;
  late MoveMessageToThreadUseCase useCase;

  setUp(() {
    repository = MockThreadMoveRepository();
    useCase = MoveMessageToThreadUseCase(
      repository,
      const MoveToThreadPolicy(threadsEnabled: true),
    );
    when(
      repository.findThreadRootFor(message),
    ).thenAnswer((_) async => threadRootId);
  });

  void verifyNothingSent() {
    verifyNever(
      repository.sendCopyToThread(
        any,
        threadRootId: anyNamed('threadRootId'),
        content: anyNamed('content'),
      ),
    );
  }

  void verifyOriginalKept() {
    verifyNever(repository.redact(any));
  }

  test('execute_sendsTheCopyIntoTheThreadThenRedactsTheOriginalOnce', () async {
    final result = await useCase.execute(message, content: content);

    expect(result, threadRootId);
    verifyInOrder([
      repository.findThreadRootFor(message),
      repository.sendCopyToThread(
        message,
        threadRootId: threadRootId,
        content: content,
      ),
      repository.redact(message),
    ]);
    verifyNoMoreInteractions(repository);
  });

  test('execute_whenNotEligible_throwsAndTouchesNothing', () async {
    final blocked = message.copyWith(
      traits: {...message.traits, MovableMessageTrait.inThread},
    );

    await expectLater(
      useCase.execute(blocked, content: content),
      throwsA(isA<MoveToThreadNotAllowedException>()),
    );
    verifyNothingSent();
    verifyOriginalKept();
  });

  test(
    'execute_whenTheQuotedMessageCannotRootAThread_keepsTheOriginal',
    () async {
      when(repository.findThreadRootFor(message)).thenAnswer((_) async => null);

      await expectLater(
        useCase.execute(message, content: content),
        throwsA(isA<MoveToThreadNoTargetException>()),
      );
      verifyNothingSent();
      verifyOriginalKept();
    },
  );

  test('execute_whenTheSendFails_keepsTheOriginal', () async {
    when(
      repository.sendCopyToThread(
        message,
        threadRootId: threadRootId,
        content: content,
      ),
    ).thenThrow(Exception('send failed'));

    await expectLater(
      useCase.execute(message, content: content),
      throwsA(
        isA<MoveToThreadSendFailedException>().having(
          (e) => e.eventId,
          'eventId',
          eventId,
        ),
      ),
    );
    verifyOriginalKept();
  });

  test('execute_whenTheRedactionFails_reportsTheCopyInTheThread', () async {
    when(repository.redact(message)).thenThrow(Exception('redact failed'));

    await expectLater(
      useCase.execute(message, content: content),
      throwsA(
        isA<MoveToThreadOriginalKeptException>().having(
          (e) => e.threadRootId,
          'threadRootId',
          threadRootId,
        ),
      ),
    );
    verify(
      repository.sendCopyToThread(
        message,
        threadRootId: threadRootId,
        content: content,
      ),
    ).called(1);
  });
}
