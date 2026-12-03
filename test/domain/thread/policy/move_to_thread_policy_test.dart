import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/thread/entities/movable_message.dart';
import 'package:twake_chat/domain/thread/policy/move_to_thread_policy.dart';

void main() {
  const eligible = MovableMessage(
    roomId: '!room:example.com',
    eventId: r'$reply',
    quotedEventId: r'$quoted',
    traits: {
      MovableMessageTrait.own,
      MovableMessageTrait.sent,
      MovableMessageTrait.copyableType,
      MovableMessageTrait.redactable,
      MovableMessageTrait.postable,
    },
  );

  const policy = MoveToThreadPolicy(threadsEnabled: true);

  test('allows_anOwnSentReplyOfACopyableTypeTheUserMayRedact', () {
    expect(policy.allows(eligible), isTrue);
  });

  test('allows_nothing_whenThreadsAreDisabled', () {
    const disabled = MoveToThreadPolicy(threadsEnabled: false);

    expect(disabled.allows(eligible), isFalse);
  });

  test('allows_nothing_whenTheMessageQuotesNoMessage', () {
    expect(policy.allows(eligible.copyWith(quotedEventId: null)), isFalse);
  });

  for (final missing in MoveToThreadPolicy.requiredTraits) {
    test('allows_nothing_whenTheMessageIsNot_${missing.name}', () {
      final message = eligible.copyWith(
        traits: eligible.traits.difference({missing}),
      );

      expect(policy.allows(message), isFalse);
    });
  }

  for (final blocking in MoveToThreadPolicy.blockingTraits) {
    test('allows_nothing_whenTheMessage_${blocking.name}', () {
      final message = eligible.copyWith(traits: {...eligible.traits, blocking});

      expect(policy.allows(message), isFalse);
    });
  }

  test('requiredAndBlockingTraits_coverEveryTrait', () {
    expect({
      ...MoveToThreadPolicy.requiredTraits,
      ...MoveToThreadPolicy.blockingTraits,
    }, MovableMessageTrait.values.toSet());
  });
}
