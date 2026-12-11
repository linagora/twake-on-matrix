import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/media_album/entities/media_event_snapshot.dart';
import 'package:twake_chat/domain/media_album/policy/media_batch_stamp.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/forwarded_event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_summary.dart';

extension EventToMediaSnapshotExtension on Event {
  String? get mediaBatchId {
    final value = content[MediaBatchStamp.contentKey];
    return value is String && value.isNotEmpty ? value : null;
  }

  /// Cheap path for the timeline pass: only an image with a batch key needs
  /// the full snapshot, everything else just ends a run.
  /// A deleted event has no batch key left; it keeps [redacted] so that it
  /// can hide inside an album or collapse with the deleted events beside it.
  MediaEventSnapshot toMediaSnapshotIfBatched({bool isThreadRoot = false}) =>
      mediaBatchId == null
      ? MediaEventSnapshot(
          eventId: eventId,
          senderId: senderId,
          originServerTs: originServerTs,
          isRedacted: redacted,
        )
      : toMediaSnapshot(isThreadRoot: isThreadRoot);

  MediaEventSnapshot toMediaSnapshot({bool isThreadRoot = false}) =>
      MediaEventSnapshot(
        eventId: eventId,
        senderId: senderId,
        originServerTs: originServerTs,
        isImage:
            type == EventTypes.Message && messageType == MessageTypes.Image,
        isFailed: status.isError,
        isRedacted: redacted,
        inThread:
            relationshipType == RelationshipTypes.thread ||
            isThreadRoot ||
            ThreadSummary.fromRoot(this) != null,
        isReply: isReplyEvent(),
        hasCaption: text.isNotEmpty && isBodyDiffersFromFilename(),
        isForwarded: isForwarded,
        batchId: mediaBatchId,
      );
}
