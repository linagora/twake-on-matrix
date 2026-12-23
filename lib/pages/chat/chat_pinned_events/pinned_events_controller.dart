import 'dart:async';

import 'package:collection/collection.dart';
import 'package:dartz/dartz.dart' hide State;
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/room/chat_get_pinned_events_state.dart';
import 'package:twake_chat/domain/usecase/room/chat_get_pinned_events_interactor.dart';
import 'package:flutter/material.dart';
import 'package:matrix/matrix.dart';

typedef JumpToPinnedMessageCallback = void Function(int index);

class PinnedEventsController {
  static const _timeDelayGetPinnedMessage = Duration(seconds: 1);

  final getPinnedMessageInteractor = getIt.get<ChatGetPinnedEventsInteractor>();

  final ValueNotifier<Event?> currentPinnedEventNotifier = ValueNotifier(null);

  final ValueNotifier<Either<Failure, Success>> getPinnedMessageNotifier =
      ValueNotifier<Either<Failure, Success>>(
        Right(ChatGetPinnedEventsInitial()),
      );

  StreamSubscription? _pinnedEventsSubscription;

  bool get hasPins => getPinnedMessageNotifier.value.fold(
    (_) => false,
    (success) => success is ChatGetPinnedEventsSuccess,
  );

  bool isCurrentPinnedEvent(Event event) {
    return currentPinnedEventNotifier.value?.eventId == event.eventId;
  }

  void getPinnedMessageAction({
    required String roomId,
    required Client client,
    bool isInitial = false,
    bool isUnpin = false,
    String? eventId,
    String? threadRootId,
    JumpToPinnedMessageCallback? jumpToPinnedMessageCallback,
  }) async {
    await Future.delayed(_timeDelayGetPinnedMessage);
    _pinnedEventsSubscription = getPinnedMessageInteractor
        .execute(
          roomId: roomId,
          client: client,
          isInitial: isInitial,
          threadRootId: threadRootId,
        )
        .listen((event) {
          final isLoading = event.fold(
            (_) => false,
            (success) => success is ChatGetPinnedEventsLoading,
          );
          if (isLoading && hasPins) return;
          try {
            getPinnedMessageNotifier.value = event;
            event.fold((_) => null, (success) {
              if (success is ChatGetPinnedEventsSuccess) {
                if (success.pinnedEvents.isNotEmpty) {
                  if (isInitial || isUnpin) {
                    updatePinnedMessage(
                      success.pinnedEvents,
                      jumpToPinnedMessageCallback: jumpToPinnedMessageCallback,
                    );
                  } else {
                    jumpToCurrentMessage(
                      success.pinnedEvents,
                      eventId: eventId,
                      jumpToPinnedMessageCallback: jumpToPinnedMessageCallback,
                    );
                  }
                }
              }
            });
          } on FlutterError catch (error) {
            Logs().e(
              "PinnedEventsController()::getPinnedMessageAction(): FlutterError: $error",
            );
          }
        });
  }

  void jumpToPinnedMessageAction(
    List<Event?> pinnedEvents, {
    void Function(String)? scrollToEventId,
  }) async {
    final nextIndex = _nextIndexOfPinnedMessage(pinnedEvents);
    final nextEvent = pinnedEvents[nextIndex];
    final currentEvent = currentPinnedEventNotifier.value;
    Logs().d(
      "PinnedEventsController()::jumpToPinnedMessage(): eventID: ${nextEvent?.eventId}",
    );
    if (currentEvent != null) {
      currentPinnedEventNotifier.value = nextEvent;
      if (scrollToEventId != null) {
        scrollToEventId.call(currentEvent.eventId);
      }
    }
  }

  int currentIndexOfPinnedMessage(List<Event?> pinnedEvents) {
    final index = pinnedEvents.indexWhere((event) {
      Logs().d(
        "PinnedEventsController()::currentIndexOfPinnedMessage(): ${currentPinnedEventNotifier.value?.eventId}",
      );
      return event?.eventId == currentPinnedEventNotifier.value?.eventId;
    });
    if (index < 0) {
      currentPinnedEventNotifier.value = pinnedEvents.first;
      return 0;
    }
    return index;
  }

  int _nextIndexOfPinnedMessage(List<Event?> pinnedEvents) {
    final currentIndex = currentIndexOfPinnedMessage(pinnedEvents);
    final index = currentIndex == 0
        ? pinnedEvents.length - 1
        : currentIndex - 1;
    return index;
  }

  void updatePinnedMessage(
    List<Event?> pinnedEvents, {
    JumpToPinnedMessageCallback? jumpToPinnedMessageCallback,
  }) {
    currentPinnedEventNotifier.value = pinnedEvents.last;
    if (pinnedEvents.isNotEmpty) {
      jumpToPinnedMessageCallback?.call(pinnedEvents.length - 1);
    }
  }

  void handlePopBack({
    required Client client,
    Object? popResult,
    String? threadRootId,
  }) {
    Logs().d(
      "PinnedEventsController()::handlePopBack(): popResult: $popResult",
    );
    if (popResult is List<Event?>) {
      if (popResult.isEmpty) {
        return;
      }
      final room = popResult.first?.room;
      if (room != null) {
        getPinnedMessageAction(
          roomId: room.id,
          client: client,
          threadRootId: threadRootId,
        );
      }
    }
  }

  void jumpToCurrentMessage(
    List<Event?> pinnedEvents, {
    JumpToPinnedMessageCallback? jumpToPinnedMessageCallback,
    String? eventId,
  }) async {
    final currentEvent = pinnedEvents.firstWhereOrNull(
      (event) => event?.eventId == eventId,
    );
    if (currentEvent == null) return;
    int index = pinnedEvents.indexOf(currentEvent);
    if (index == -1) {
      index = 0;
    }
    currentPinnedEventNotifier.value = currentEvent;
    jumpToPinnedMessageCallback?.call(index);
  }

  void dispose() {
    currentPinnedEventNotifier.dispose();
    getPinnedMessageNotifier.dispose();
    _pinnedEventsSubscription?.cancel();
  }
}
