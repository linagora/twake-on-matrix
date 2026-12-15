import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';

abstract interface class AssistantConsentSource {
  Stream<AssistantConsent> watchConsent({
    required String userId,
    required String roomId,
  });

  Future<void> loadStoredConsent({
    required String userId,
    required String roomId,
  });

  Future<void> saveAnswer({
    required String userId,
    required String roomId,
    required String assistantId,
    required bool accepted,
  });
}
