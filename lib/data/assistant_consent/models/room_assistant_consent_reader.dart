import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/assistant_consent/models/assistant_consent_content.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/policy/assistant_request_waiting_policy.dart';

class RoomAssistantConsentReader {
  const RoomAssistantConsentReader({
    AssistantConsentContent content = const AssistantConsentContent(),
    AssistantRequestWaitingPolicy policy =
        const AssistantRequestWaitingPolicy(),
  }) : _content = content,
       _policy = policy;

  final AssistantConsentContent _content;
  final AssistantRequestWaitingPolicy _policy;

  AssistantConsent consentOf(Room room) {
    if (!room.encrypted) return const AssistantConsent();
    return AssistantConsent(
      requests: [
        for (final event in _eventsOf(
          room,
          AssistantConsentContent.requestType,
        ))
          ?_content.requestOf(
            senderId: event.senderId,
            stateKey: event.stateKey,
            content: event.content,
            sentAt: event.originServerTs,
          ),
      ],
      answers: [
        for (final event in _eventsOf(
          room,
          AssistantConsentContent.consentType,
        ))
          ..._content.answersOf(
            senderId: event.senderId,
            stateKey: event.stateKey,
            content: event.content,
            sentAt: event.originServerTs,
          ),
      ],
    );
  }

  int waitingCountOf(Room room) {
    final consent = consentOf(room);
    if (consent.requests.isEmpty) return 0;
    final userId = room.client.userID;
    if (userId == null) return 0;
    return _policy.requestsWaitingFor(consent, userId).length;
  }

  Iterable<Event> _eventsOf(Room room, String type) =>
      room.states[type]?.values.whereType<Event>() ?? const [];
}
