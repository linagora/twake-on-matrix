import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_local_echo_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_text_content_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_send_target.dart';

/// Sends a composer text, split into several messages when it is longer than
/// [MessageSplitter.maxLength]. Parts are sent one after the other, the reply
/// goes on the first one, and a failed part does not stop the next ones.
/// Edits and commands are never split; editing a file only changes its
/// caption. Sends go through [sendQueue], so a
/// text sent meanwhile cannot land between two parts.
final class SendTextMessageInteractor {
  const SendTextMessageInteractor({
    required this.splitter,
    required this.sendQueue,
  });

  final MessageSplitter splitter;

  final RoomSendQueueService sendQueue;

  /// Completes once the text is sent, after the sends queued before it in
  /// the same room. Throws when an edit or a command fails, a failed part is
  /// only logged. The next send of the room starts once this text is shown:
  /// offline, it stays pending and the next one must not wait with it.
  Future<void> execute({
    required Room room,
    required String text,
    Event? inReplyTo,
    Event? editEvent,
    Event? editVersion,
    ThreadSendTarget? thread,
    Map<String, Object?> extraContent = const {},
  }) async {
    final ({Future<void> sent}) sending = await sendQueue.enqueue(
      room.id,
      () => _start(
        room: room,
        text: text,
        inReplyTo: inReplyTo,
        editEvent: editEvent,
        editVersion: editVersion,
        thread: thread,
        extraContent: extraContent,
      ),
    );
    await sending.sent;
  }

  Future<({Future<void> sent})> _start({
    required Room room,
    required String text,
    required Map<String, Object?> extraContent,
    Event? inReplyTo,
    Event? editEvent,
    Event? editVersion,
    ThreadSendTarget? thread,
  }) async {
    if (editEvent != null && editEvent.hasAttachment) {
      final send = await room.startSend(
        () => room.sendEvent(
          _captionEditContent(room, editEvent, text),
          editEventId: editEvent.eventId,
        ),
      );
      return (sent: send.done);
    }

    if (room.isKnownCommand(text)) {
      final send = await room.startSend(
        () => room.sendTextEvent(
          text,
          inReplyTo: inReplyTo,
          editEventId: editEvent?.eventId,
          // An edit copies the thread relation into `m.new_content`: it is
          // not a reply.
          threadRootEventId: editEvent == null
              ? thread?.rootEventId ??
                    (inReplyTo == null
                        ? null
                        : ThreadRules.threadRootOf(inReplyTo))
              : null,
          threadLastEventId: editEvent == null ? thread?.lastEventId : null,
        ),
      );
      return (sent: send.done);
    }

    if (editEvent != null) {
      final send = await room.startSend(
        () => room.sendMarkdownTextEvent(
          text,
          extraContent: {
            ...(editVersion ?? editEvent).customContent,
            ...extraContent,
          },
          inReplyTo: inReplyTo,
          editEventId: editEvent.eventId,
        ),
      );
      return (sent: send.done);
    }

    final List<String> parts = splitter.split(text);
    var target = thread;
    // A reply to a message of a thread, sent from the room, goes there too.
    final String? rootId =
        thread?.rootEventId ??
        (inReplyTo == null ? null : ThreadRules.threadRootOf(inReplyTo));
    final List<Future<void>> sends = [];
    for (final (int index, String part) in parts.indexed) {
      final send = await room.startSend(
        () => room.sendMarkdownTextEvent(
          part,
          extraContent: extraContent,
          inReplyTo: index == 0 ? inReplyTo : null,
          threadRootEventId: rootId,
          threadLastEventId: target?.lastEventId,
        ),
      );
      final bool isFollowedInThread =
          rootId != null && index < parts.length - 1;
      if (!isFollowedInThread) {
        sends.add(_logFailure(send.done, room, index, parts.length));
        continue;
      }
      // The next part follows this one in the thread: it needs its id.
      final String? sentId = await _logFailure(
        send.done,
        room,
        index,
        parts.length,
      );
      if (sentId != null) {
        target = ThreadSendTarget(rootEventId: rootId, lastEventId: sentId);
      }
    }
    return (sent: Future.wait(sends));
  }

  // The part is already in error in the timeline, the next ones go on.
  Future<String?> _logFailure(
    Future<String?> send,
    Room room,
    int index,
    int count,
  ) async {
    try {
      return await send;
    } on Exception catch (error, stackTrace) {
      Logs().e(
        'SendTextMessageInteractor::_start(): part ${index + 1}/$count '
        'failed in room ${room.id}',
        error,
        stackTrace,
      );
      return null;
    }
  }

  // The file stays, only the caption changes; the name goes to `filename`.
  Map<String, Object?> _captionEditContent(
    Room room,
    Event media,
    String caption,
  ) {
    final Map<String, Object?> content = Map.of(media.content)
      ..remove('body')
      ..remove('format')
      ..remove('formatted_body')
      ..remove('m.mentions')
      ..remove('m.relates_to')
      ..remove('m.new_content');
    return {
      ...room.getEventContentFromMsgText(
        message: caption,
        msgtype: media.messageType,
      ),
      'filename': media.content['filename'] ?? media.body,
      ...content,
    };
  }
}
