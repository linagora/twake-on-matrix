import 'dart:async';

import 'package:twake_chat/domain/scheduled_message/entities/scheduled_message.dart';
import 'package:twake_chat/domain/scheduled_message/exceptions/scheduled_message_exception.dart';
import 'package:twake_chat/domain/scheduled_message/sources/scheduled_message_source.dart';

class FakeScheduledMessageSource implements ScheduledMessageSource {
  final calls = <String>[];
  ScheduledMessageException? scheduleError;
  final cancelErrors = <String, ScheduledMessageException>{};
  ScheduledMessageException? sendNowError;
  bool supported = true;
  ScheduledMessageException? supportError;
  int supportChecks = 0;
  Completer<void>? scheduleGate;
  Completer<void>? supportGate;
  List<ScheduledMessage> messages = const [];
  ScheduledMessageException? listError;
  Completer<void>? listGate;

  @override
  Future<bool> isSupported() async {
    supportChecks++;
    await supportGate?.future;
    if (supportError case final error?) throw error;
    return supported;
  }

  @override
  Future<List<ScheduledMessage>> list(String roomId) async {
    calls.add('list $roomId');
    final listed = messages;
    await listGate?.future;
    if (listError case final error?) throw error;
    return listed;
  }

  @override
  Future<String> schedule({
    required String roomId,
    required String text,
    required DateTime sendAt,
    String? replyToEventId,
  }) async {
    calls.add('schedule $text $replyToEventId');
    await scheduleGate?.future;
    if (scheduleError case final error?) throw error;
    return 'new';
  }

  @override
  Future<String> scheduleAgain(
    ScheduledMessage message, {
    required DateTime sendAt,
    String? text,
  }) async {
    calls.add('again ${message.id} $text');
    if (scheduleError case final error?) throw error;
    return 'new';
  }

  @override
  Future<void> cancel(String id) async {
    calls.add('cancel $id');
    if (cancelErrors[id] case final error?) throw error;
  }

  @override
  Future<void> sendNow(ScheduledMessage message) async {
    calls.add('send now ${message.id}');
    if (sendNowError case final error?) throw error;
  }
}
