import 'dart:async';

import 'package:collection/collection.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/assistant_consent/models/assistant_consent_content.dart';
import 'package:twake_chat/data/assistant_consent/models/room_assistant_consent_reader.dart';
import 'package:twake_chat/domain/assistant_consent/entities/assistant_consent.dart';
import 'package:twake_chat/domain/assistant_consent/exceptions/assistant_consent_exception.dart';
import 'package:twake_chat/domain/assistant_consent/sources/assistant_consent_source.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';

class AssistantConsentSourceImpl implements AssistantConsentSource {
  AssistantConsentSourceImpl(
    this._clients, {
    required RoomSendQueueService saves,
    RoomAssistantConsentReader reader = const RoomAssistantConsentReader(),
    AssistantConsentContent content = const AssistantConsentContent(),
    DateTime Function()? now,
  }) : _saves = saves,
       _reader = reader,
       _content = content,
       _now = now ?? DateTime.now;

  final List<Client> _clients;
  final RoomSendQueueService _saves;
  final RoomAssistantConsentReader _reader;
  final AssistantConsentContent _content;
  final DateTime Function() _now;

  static const _stateTypes = {
    AssistantConsentContent.requestType,
    AssistantConsentContent.consentType,
  };

  @override
  Stream<AssistantConsent> watchConsent({
    required String userId,
    required String roomId,
  }) {
    StreamSubscription<SyncUpdate>? syncs;
    final controller = StreamController<AssistantConsent>(
      onCancel: () => syncs?.cancel(),
    );
    void fail(AssistantConsentException error, StackTrace stackTrace) {
      controller.addError(error, stackTrace);
      unawaited(controller.close());
    }

    controller.onListen = () async {
      try {
        await _loadStatesStoredBeforeTheyWereImportant(_roomOf(userId, roomId));
        if (!controller.hasListener) return;
        final room = _roomOf(userId, roomId);
        var current = _reader.consentOf(room);
        controller.add(current);
        syncs = room.client.onSync.stream.listen((_) {
          try {
            final next = _reader.consentOf(_roomOf(userId, roomId));
            if (next == current) return;
            current = next;
            controller.add(next);
          } on AssistantConsentException catch (e, s) {
            fail(e, s);
          }
        });
      } on AssistantConsentException catch (e, s) {
        fail(e, s);
      }
    };
    return controller.stream;
  }

  @override
  Future<void> saveAnswer({
    required String userId,
    required String roomId,
    required String assistantId,
    required bool accepted,
  }) async {
    final room = _roomOf(userId, roomId);
    if (!room.canChangeStateEvent(AssistantConsentContent.consentType)) {
      throw const AssistantConsentAnswerForbidden();
    }
    try {
      await _saves.enqueue('$userId $roomId', () async {
        final previous = await _savedAnswersOf(room.client, roomId, userId);
        await room.client.setRoomStateWithKey(
          roomId,
          AssistantConsentContent.consentType,
          userId,
          _content.answerContent(
            previous: previous,
            assistantId: assistantId,
            accepted: accepted,
            now: _now(),
          ),
        );
      });
    } on MatrixException catch (e, s) {
      Logs().w('AssistantConsentSourceImpl::saveAnswer', e, s);
      if (e.error == MatrixError.M_FORBIDDEN) {
        throw const AssistantConsentAnswerForbidden();
      }
      throw const AssistantConsentAnswerFailed();
    } on Exception catch (e, s) {
      Logs().w('AssistantConsentSourceImpl::saveAnswer', e, s);
      throw const AssistantConsentAnswerFailed();
    }
  }

  Future<void> _loadStatesStoredBeforeTheyWereImportant(Room room) async {
    try {
      final stored = await room.client.database
          .getUnimportantRoomEventStatesForRoom(
            room.client.importantStateEvents.difference(_stateTypes).toList(),
            room,
          );
      for (final event in stored) {
        if (!_stateTypes.contains(event.type) ||
            room.getState(event.type, event.stateKey ?? '') != null) {
          continue;
        }
        room.setState(event);
      }
    } on Exception catch (e, s) {
      Logs().w('AssistantConsentSourceImpl::watchConsent', e, s);
    }
  }

  Future<List<AssistantAnswer>> _savedAnswersOf(
    Client client,
    String roomId,
    String userId,
  ) async {
    try {
      final event = await client.getRoomStateWithKey(
        roomId,
        AssistantConsentContent.consentType,
        userId,
        format: Format.event,
      );
      return _content.answersOfStateEvent(event) ??
          (throw const AssistantConsentAnswerFailed());
    } on MatrixException catch (e) {
      if (e.error == MatrixError.M_NOT_FOUND) return const [];
      rethrow;
    }
  }

  Room _roomOf(String userId, String roomId) =>
      _clients
          .firstWhereOrNull((client) => client.userID == userId)
          ?.getRoomById(roomId) ??
      (throw const AssistantConsentRoomNotFound());
}
