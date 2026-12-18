import 'package:twake_chat/domain/shared_chats/entities/shared_chat.dart';

SharedChat sharedChatFixture({required String roomId, required String name}) =>
    SharedChat(
      roomId: roomId,
      name: name,
      isNamed: true,
      personName: 'Bob',
      memberCount: 3,
      hasMessage: true,
      lastActivity: DateTime(2026),
    );
