import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';

final _variationSelectors = RegExp('[\uFE0E\uFE0F]');

/// Reactions that differ only by a variation selector (`❤` and `❤️`) are shown
/// as one reaction, so they are the same reaction here too.
bool _isSameReaction(String emoji, String? reactionKey) =>
    reactionKey != null &&
    emoji.replaceAll(_variationSelectors, '') ==
        reactionKey.replaceAll(_variationSelectors, '');

String? _keyOf(Event reaction) => reaction.content
    .tryGetMap<String, Object?>('m.relates_to')
    ?.tryGet<String>('key');

bool hasSentReaction(String emoji, List<Event> myReactions) => myReactions.any(
  (e) => e.status.isSent && _isSameReaction(emoji, _keyOf(e)),
);

/// Toggles the current user's reaction on an event.
///
/// - [room] takes no reaction any more (the other person left, say, while a
///   picker was open): do nothing.
/// - One of [myReactions] still sending: ignore the tap, its echo has no
///   event id to redact yet.
/// - [react] already matches [hasSentReaction]: a Retry whose first request
///   reached the server, so only my other reactions are removed.
/// - No sent reaction: send [emoji].
/// - Same emoji already reacted (ignoring variation selectors): remove it,
///   and keep my other reactions.
/// - Another emoji: send [emoji], then, only if it was sent, remove all my
///   sent reactions so a leftover from a failed change goes too.
///
/// Once [emoji] is sent, my reactions whose send failed are dropped.
Future<void> toggleReaction({
  required Room room,
  required String emoji,
  required List<Event> myReactions,
  required Future<bool> Function() sendReaction,
  bool? react,
}) async {
  if (!room.canSendReactions) return;
  if (myReactions.any((e) => e.status.isSending)) return;
  final sent = myReactions.where((e) => e.status.isSent).toList();
  final failed = myReactions.where((e) => e.status.isError).toList();
  final alreadyDone =
      react != null && hasSentReaction(emoji, myReactions) == react;
  if (alreadyDone && react == true) {
    return _removeOthers(emoji, sent: sent, failed: failed);
  }
  if (alreadyDone) return;
  if (sent.isEmpty) return _sendFirst(sendReaction, failed: failed);
  final same = sent.where((e) => _isSameReaction(emoji, _keyOf(e)));
  if (same.isNotEmpty) {
    await Future.wait(same.map((e) => e.redactEvent()));
    return;
  }
  // A redaction synced before the new local echo would empty the row (#2364).
  if (!await sendReaction()) return;
  await Future.wait([
    ...sent.map((e) => e.redactEvent()),
    ...failed.map((e) => e.cancelSend()),
  ]);
}

Future<void> _removeOthers(
  String emoji, {
  required List<Event> sent,
  required List<Event> failed,
}) => Future.wait([
  ...sent
      .where((e) => !_isSameReaction(emoji, _keyOf(e)))
      .map((e) => e.redactEvent()),
  ...failed.map((e) => e.cancelSend()),
]);

Future<void> _sendFirst(
  Future<bool> Function() sendReaction, {
  required List<Event> failed,
}) async {
  if (!await sendReaction()) return;
  await Future.wait(failed.map((e) => e.cancelSend()));
}
