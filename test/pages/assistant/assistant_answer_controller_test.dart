import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/assistant/datasources_impl/matrix_assistant_answer_source.provider.dart';
import 'package:twake_chat/domain/assistant/exceptions/assistant_exception.dart';
import 'package:twake_chat/domain/assistant/sources/assistant_answer_source.dart';
import 'package:twake_chat/pages/assistant/providers/assistant_answer_controller.dart';
import 'package:twake_chat/pages/assistant/states/assistant_answer_state.dart';
import 'package:twake_chat/providers/room_send_queue_service_provider.dart';

const _me = '@me:example.com';
const _other = '@other:example.com';
const _roomId = '!room:example.com';

const _ready = AssistantAnswerState.ready();
const _sending = AssistantAnswerState.sending();
const _failed = AssistantAnswerState.failed(text: 'yes');

typedef _Transition = (
  AssistantAnswerState,
  String,
  AssistantAnswerState,
  List<String>,
);

const _transitions = <_Transition>[
  (_ready, 'answer', _sending, ['no']),
  (_ready, 'retry', _ready, []),
  (_sending, 'answer', _sending, []),
  (_sending, 'retry', _sending, []),
  (_failed, 'answer', _failed, []),
  (_failed, 'retry', _sending, ['yes']),
];

class _Source implements AssistantAnswerSource {
  final sent = <String>[];
  final gates = <Completer<void>>[];

  @override
  Future<({Future<void> sent})> send({
    required String roomId,
    required String text,
    required String transactionId,
  }) async {
    sent.add(text);
    final gate = Completer<void>();
    gates.add(gate);
    return (sent: gate.future);
  }
}

void main() {
  late _Source mine;
  late _Source others;
  late ProviderContainer container;

  setUp(() {
    mine = _Source();
    others = _Source();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        assistantAnswerSourceProvider(_me).overrideWithValue(mine),
        assistantAnswerSourceProvider(_other).overrideWithValue(others),
      ],
    );
  });

  AssistantAnswerControllerProvider providerOf(
    String userId, [
    String questionEventId = r'$q1',
  ]) => assistantAnswerControllerProvider(
    userId: userId,
    roomId: _roomId,
    questionEventId: questionEventId,
  );

  AssistantAnswerState stateOf(String userId, [String question = r'$q1']) =>
      container.read(providerOf(userId, question));

  AssistantAnswerController controller([String userId = _me]) =>
      container.read(providerOf(userId).notifier);

  Future<void> pump() => Future<void>.delayed(Duration.zero);

  test('stays sending once the answer is out', () async {
    final answered = controller().answer('yes');
    await pump();
    expect(stateOf(_me), const AssistantAnswerState.sending());

    mine.gates.single.complete();
    await answered;

    expect(stateOf(_me), const AssistantAnswerState.sending());
  });

  test('a second tap sends nothing', () async {
    unawaited(controller().answer('yes'));
    unawaited(controller().answer('no'));
    await pump();

    expect(mine.sent, ['yes']);
  });

  test('a failed answer can only be retried, with the same words', () async {
    final answered = controller().answer('yes');
    await pump();
    mine.gates.single.completeError(const AssistantAnswerNotSent());
    await answered;
    expect(stateOf(_me), const AssistantAnswerState.failed(text: 'yes'));

    unawaited(controller().answer('no'));
    unawaited(controller().retry());
    unawaited(controller().retry());
    await pump();

    expect(mine.sent, ['yes', 'yes']);
    expect(stateOf(_me), const AssistantAnswerState.sending());
  });

  test('there is nothing to retry before a failure', () async {
    await controller().retry();

    expect(mine.sent, isEmpty);
    expect(stateOf(_me), const AssistantAnswerState.ready());
  });

  test('keeps the answer of each account and question apart', () async {
    unawaited(controller().answer('yes'));
    await pump();

    expect(stateOf(_other), const AssistantAnswerState.ready());
    expect(stateOf(_me, r'$q2'), const AssistantAnswerState.ready());

    mine.gates.single.complete();
    unawaited(controller(_other).answer('no'));
    await pump();
    expect(others.sent, ['no']);
    expect(mine.sent, ['yes']);
  });

  test('keeps the state while nothing watches it', () async {
    unawaited(controller().answer('yes'));
    await container.pump();

    expect(stateOf(_me), const AssistantAnswerState.sending());
  });

  test('waits for the messages queued before it in the room', () async {
    final typed = Completer<void>();
    unawaited(
      container
          .read(roomSendQueueServiceProvider)
          .enqueue(_roomId, () => typed.future),
    );

    unawaited(controller().answer('yes'));
    await pump();
    expect(mine.sent, isEmpty);

    typed.complete();
    await pump();
    expect(mine.sent, ['yes']);
  });

  test('a failure after the app container is gone throws nothing', () async {
    final answered = controller().answer('yes');
    await pump();

    container.dispose();
    mine.gates.single.completeError(const AssistantAnswerNotSent());

    await expectLater(answered, completes);
  });

  Future<void> bringTo(
    AssistantAnswerController notifier,
    AssistantAnswerState from,
    _Source source,
  ) async {
    if (from == _ready) return;
    final first = notifier.answer('yes');
    await pump();
    if (from == _failed) {
      source.gates.last.completeError(const AssistantAnswerNotSent());
      await first;
      return;
    }
    source.gates.last.complete();
  }

  Future<void> releaseGates(_Source source) async {
    for (final gate in source.gates.where((gate) => !gate.isCompleted)) {
      gate.complete();
    }
    await pump();
  }

  Future<void> checkTransition(
    AssistantAnswerControllerProvider provider,
    _Transition transition,
    _Source source,
  ) async {
    final (from, action, to, sends) = transition;
    final notifier = container.read(provider.notifier);
    await bringTo(notifier, from, source);
    expect(container.read(provider), from);
    source.sent.clear();

    unawaited(action == 'answer' ? notifier.answer('no') : notifier.retry());
    await pump();

    expect(container.read(provider), to, reason: '$action from $from');
    expect(source.sent, sends, reason: '$action from $from');
    await releaseGates(source);
  }

  test('every transition from every state, for every account', () async {
    var question = 0;
    for (final (userId, source) in [(_me, mine), (_other, others)]) {
      for (final transition in _transitions) {
        final provider = providerOf(userId, 'question${question++}');
        await checkTransition(provider, transition, source);
      }
    }
  });
}
