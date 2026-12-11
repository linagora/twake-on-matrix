import 'dart:async';

import 'package:twake_chat/domain/room_notifications/repositories/mobile_notifications_repository.dart';

class FakeMobileNotificationsRepository
    implements MobileNotificationsRepository {
  FakeMobileNotificationsRepository({
    this.isEnabled = true,
    this.isLoading = false,
  });

  bool isEnabled;

  final bool isLoading;

  final List<({String roomId, bool isEnabled})> saves = [];

  Exception? failure;

  Completer<void>? hold;

  final changes = StreamController<bool>.broadcast();

  @override
  Stream<bool> watchMobileNotifications(String roomId) async* {
    if (!isLoading) yield isEnabled;
    yield* changes.stream;
  }

  @override
  Future<void> setMobileNotifications(
    String roomId, {
    required bool isEnabled,
  }) async {
    saves.add((roomId: roomId, isEnabled: isEnabled));
    await hold?.future;
    final failure = this.failure;
    if (failure != null) throw failure;
  }
}
