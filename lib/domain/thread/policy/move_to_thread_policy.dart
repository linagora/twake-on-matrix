import 'package:twake_chat/domain/thread/entities/movable_message.dart';

final class MoveToThreadPolicy {
  const MoveToThreadPolicy({required this.threadsEnabled});

  final bool threadsEnabled;

  static const Set<MovableMessageTrait> requiredTraits = {
    MovableMessageTrait.own,
    MovableMessageTrait.sent,
    MovableMessageTrait.copyableType,
    MovableMessageTrait.redactable,
    MovableMessageTrait.postable,
  };

  static const Set<MovableMessageTrait> blockingTraits = {
    MovableMessageTrait.inThread,
    MovableMessageTrait.startsThread,
    MovableMessageTrait.quotesDeletedMessage,
  };

  bool allows(MovableMessage message) =>
      threadsEnabled &&
      message.quotedEventId != null &&
      message.traits.containsAll(requiredTraits) &&
      message.traits.intersection(blockingTraits).isEmpty;
}
