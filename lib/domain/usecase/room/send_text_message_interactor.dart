import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/domain/services/message_splitter.dart';
import 'package:twake_chat/domain/services/room_send_queue_service.dart';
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
  /// only logged.
  Future<void> execute({
    required Room room,
    required String text,
    Event? inReplyTo,
    Event? editEvent,
    Event? editVersion,
    ThreadSendTarget? thread,
    Map<String, Object?> extraContent = const {},
  }) => sendQueue.enqueue(
    room.id,
    () => _send(
      room: room,
      text: text,
      inReplyTo: inReplyTo,
      editEvent: editEvent,
      editVersion: editVersion,
      thread: thread,
      extraContent: extraContent,
    ),
  );

  Future<void> _send({
    required Room room,
    required String text,
    required Map<String, Object?> extraContent,
    Event? inReplyTo,
    Event? editEvent,
    Event? editVersion,
    ThreadSendTarget? thread,
  }) async {
    if (editEvent != null && editEvent.hasAttachment) {
      await room.sendEvent(
        _captionEditContent(room, editEvent, text),
        editEventId: editEvent.eventId,
      );
      return;
    }

    final bool isCommand = _isKnownCommand(room, text);
    if (editEvent != null || isCommand) {
      await room.sendTextEventWithContent(
        text,
        extraContent: {
          ...?(editVersion ?? editEvent)?.customContent,
          ...extraContent,
        },
        inReplyTo: inReplyTo,
        editEventId: editEvent?.eventId,
        parseCommands: isCommand,
        // An edit copies the thread relation into `m.new_content`: it is not
        // a reply.
        threadRootEventId: editEvent == null
            ? thread?.rootEventId ??
                  (inReplyTo == null
                      ? null
                      : ThreadRules.threadRootOf(inReplyTo))
            : null,
        threadLastEventId: editEvent == null ? thread?.lastEventId : null,
      );
      return;
    }

    final List<String> parts = splitter.split(text);
    var target = thread;
    // A reply to a message of a thread, sent from the room, goes there too.
    final String? rootId =
        thread?.rootEventId ??
        (inReplyTo == null ? null : ThreadRules.threadRootOf(inReplyTo));
    for (final (int index, String part) in parts.indexed) {
      try {
        final String? sentId = await room.sendTextEventWithContent(
          part,
          extraContent: extraContent,
          inReplyTo: index == 0 ? inReplyTo : null,
          // A part starting with "/" is not a command.
          parseCommands: false,
          threadRootEventId: rootId,
          threadLastEventId: target?.lastEventId,
        );
        // The next part follows this one in the thread.
        if (sentId != null && rootId != null) {
          target = ThreadSendTarget(rootEventId: rootId, lastEventId: sentId);
        }
      } on Exception catch (error, stackTrace) {
        // The part is already in error in the timeline, keep going.
        Logs().e(
          'SendTextMessageInteractor::_send(): part '
          '${index + 1}/${parts.length} failed in room ${room.id}',
          error,
          stackTrace,
        );
      }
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

  bool _isKnownCommand(Room room, String text) {
    if (!text.startsWith('/')) return false;
    final String name = text.substring(1).split(' ').first.toLowerCase();
    return room.client.commands.containsKey(name);
  }
}
