import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/pages/chat/events/message_reactions_bottom_sheet.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:flutter/material.dart';

import 'package:linagora_design_flutter/reaction/linagora_reaction_chip.dart';
import 'package:linagora_design_flutter/reaction/linagora_reactions.dart';
import 'package:matrix/matrix.dart';

import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/mxc_image.dart';

part 'message_reactions.freezed.dart';

class MessageReactions extends StatelessWidget {
  final Event event;
  final Timeline timeline;

  /// Every image of an album, when [event] leads one: their reactions are
  /// shown as one list, and a new reaction goes to [event].
  final List<Event>? albumEvents;

  const MessageReactions(
    this.event,
    this.timeline, {
    this.albumEvents,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final allReactionEvents = {
      for (final reacted in albumEvents ?? [event])
        ...reacted.aggregatedEvents(timeline, RelationshipTypes.reaction),
    };
    final client = Matrix.of(context).client;
    final reactionList = groupReactions(allReactionEvents, client.userID);
    return Material(
      color: Colors.transparent,
      child: ReactionsList(
        reactionList: reactionList,
        allReactionEvents: allReactionEvents,
        event: event,
        client: client,
      ),
    );
  }
}

final _variationSelectors = RegExp('[\uFE0E\uFE0F]');

String _groupKey(String key) => key.replaceAll(_variationSelectors, '');

// Emoji presentation first, text presentation last, so the shown variant
// does not depend on the arrival order.
int _keyRank(String key) => key.contains('\uFE0F')
    ? 0
    : key.contains('\uFE0E')
    ? 2
    : 1;

String _shownKey(String current, String candidate) {
  final byRank = _keyRank(candidate).compareTo(_keyRank(current));
  if (byRank != 0) return byRank < 0 ? candidate : current;
  return candidate.compareTo(current) < 0 ? candidate : current;
}

String? _reactionKey(Event event) => event.content
    .tryGetMap<String, dynamic>('m.relates_to')
    ?.tryGet<String>('key');

List<ReactionEntry> groupReactions(Iterable<Event> events, String? userId) {
  final reactionMap = <String, ReactionEntry>{};
  final sendersByGroup = <String, Set<String>>{};
  final firstSentAt = <String, DateTime>{};
  final shownKeys = <String, String>{};
  for (final e in events) {
    final key = _reactionKey(e);
    if (key == null) continue;
    final groupKey = _groupKey(key);
    final shown = shownKeys[groupKey];
    shownKeys[groupKey] = shown == null ? key : _shownKey(shown, key);
    final sentAt = firstSentAt[groupKey];
    if (sentAt == null || e.originServerTs.isBefore(sentAt)) {
      firstSentAt[groupKey] = e.originServerTs;
    }
    if (!(sendersByGroup[groupKey] ??= {}).add(e.senderId)) continue;
    final entry =
        reactionMap[groupKey] ??
        ReactionEntry(key: key, count: 0, reacted: false, reactors: []);
    reactionMap[groupKey] = entry.copyWith(
      count: entry.count + 1,
      reactors: [...?entry.reactors, e.senderFromMemoryOrFallback],
      reacted: entry.reacted || e.senderId == userId,
    );
  }
  // The arrival order differs between history and live sync, so it cannot
  // break ties.
  final groupKeys = reactionMap.keys.toList()
    ..sort((a, b) {
      final byCount = reactionMap[b]!.count.compareTo(reactionMap[a]!.count);
      if (byCount != 0) return byCount;
      final mine = reactionMap[a]!.reacted;
      if (mine != reactionMap[b]!.reacted) return mine ? -1 : 1;
      final bySentAt = firstSentAt[a]!.compareTo(firstSentAt[b]!);
      if (bySentAt != 0) return bySentAt;
      return a.compareTo(b);
    });
  return [
    for (final groupKey in groupKeys)
      reactionMap[groupKey]!.copyWith(key: shownKeys[groupKey]!),
  ];
}

class ReactionsList extends StatelessWidget {
  const ReactionsList({
    super.key,
    required this.reactionList,
    required this.allReactionEvents,
    required this.event,
    required this.client,
  });

  final List<ReactionEntry> reactionList;
  final Set<Event> allReactionEvents;
  final Event event;
  final Client client;

  @override
  Widget build(BuildContext context) {
    final isDirectChat = event.room.isDirectChat;
    final canReact = event.room.canSendReactions;
    final l10n = L10n.of(context)!;
    return LinagoraReactions(
      reactions: reactionList.map((r) {
        final count = isDirectChat || r.count <= 1 ? null : r.count;
        final semanticLabel = l10n.reactionSemanticLabel(
          r.isCustomEmoji ? l10n.customEmoji : r.key,
          r.count,
        );
        final VoidCallback? onTap = canReact
            ? () => unawaited(_toggleReaction(context, r))
            : null;
        return r.isCustomEmoji
            ? LinagoraReactionChip.image(
                image: r.customEmojiImage,
                count: count,
                semanticLabel: semanticLabel,
                selected: r.reacted,
                onTap: onTap,
              )
            : LinagoraReactionChip(
                emoji: r.key,
                count: count,
                semanticLabel: semanticLabel,
                selected: r.reacted,
                onTap: onTap,
              );
      }).toList(),
      showAllSemanticLabel: isDirectChat ? null : l10n.showAllReactions,
      onShowAll: isDirectChat
          ? null
          : (details) => _handleDisplayReactionsInfo(
              context: context,
              tapDownDetails: details,
            ),
    );
  }

  Future<void> _toggleReaction(
    BuildContext context,
    ReactionEntry reaction,
  ) async {
    try {
      if (!reaction.reacted) {
        await event.room.sendReaction(event.eventId, reaction.key);
        return;
      }
      final groupKey = _groupKey(reaction.key);
      final ownReactions = allReactionEvents.where(
        (e) =>
            e.senderId == e.room.client.userID &&
            _groupKey(_reactionKey(e) ?? '') == groupKey,
      );
      await Future.wait(ownReactions.map((e) => e.redactEvent()));
    } catch (e, s) {
      Logs().e('Failed to toggle reaction ${reaction.key}', e, s);
      if (!context.mounted) return;
      TwakeSnackBar.showError(
        context,
        L10n.of(context)!.oopsSomethingWentWrong,
        onRetry: () => _toggleReaction(context, reaction),
      );
    }
  }

  void _handleDisplayReactionInfoWeb({
    required BuildContext context,
    required TapDownDetails tapDownDetails,
  }) {
    final offset = tapDownDetails.globalPosition;
    final double positionLeftTap = offset.dx;
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final double availableRightSpace = screenWidth - positionLeftTap;
    final double positionBottomTap = offset.dy;
    final double heightScreen = MediaQuery.sizeOf(context).height;
    final double availableBottomSpace = heightScreen - positionBottomTap;
    double? positionLeft;
    double? positionRight;
    double? positionTop;
    double? positionBottom;
    Alignment alignment = Alignment.topLeft;

    if (availableRightSpace < AppConfig.defaultMaxWidthReactionsView) {
      positionRight = screenWidth - positionLeftTap;
      alignment = Alignment.topRight;
    } else {
      positionLeft = positionLeftTap;
    }

    if (availableBottomSpace < AppConfig.defaultMaxHeightReactionsView) {
      positionBottom = availableBottomSpace;
    } else {
      positionTop = positionBottomTap;
    }

    showDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: false,
      builder: (dialogContext) => GestureDetector(
        onTap: Navigator.of(dialogContext).pop,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            height: 56,
            width: double.infinity,
            color: Colors.transparent,
            child: Stack(
              children: [
                Positioned(
                  left: positionLeft,
                  top: positionTop,
                  bottom: positionBottom,
                  right: positionRight,
                  child: Align(
                    alignment: alignment,
                    child: Container(
                      width: AppConfig.defaultMaxWidthReactionsView,
                      height: AppConfig.defaultMaxHeightReactionsView,
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(
                              context,
                            ).colorScheme.shadow.withValues(alpha: 0.15),
                            offset: const Offset(0, 4),
                            blurRadius: 8,
                            spreadRadius: 3,
                          ),
                          BoxShadow(
                            color: Theme.of(
                              context,
                            ).colorScheme.shadow.withValues(alpha: 0.3),
                            offset: const Offset(0, 1),
                            blurRadius: 3,
                            spreadRadius: 0,
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: MessageReactionsBottomSheet(
                          reactionList: reactionList,
                          scrollController: ScrollController(),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _handleDisplayReactionsInfo({
    required BuildContext context,
    required TapDownDetails tapDownDetails,
  }) async {
    final responsive = getIt.get<ResponsiveUtils>();
    if (!responsive.isMobile(context)) {
      _handleDisplayReactionInfoWeb(
        context: context,
        tapDownDetails: tapDownDetails,
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(28),
          topRight: Radius.circular(28),
        ),
      ),
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Container(
        width: double.infinity,
        padding: MediaQuery.viewInsetsOf(context),
        child: DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.5,
          maxChildSize: 0.8,
          expand: false,
          builder: (BuildContext context, ScrollController scrollController) {
            return MessageReactionsBottomSheet(
              reactionList: reactionList,
              scrollController: scrollController,
            );
          },
        ),
      ),
    );
  }
}

@freezed
abstract class ReactionEntry with _$ReactionEntry {
  const factory ReactionEntry({
    required String key,
    required int count,
    required bool reacted,
    List<User>? reactors,
  }) = _ReactionEntry;
}

extension ReactionEntryCustomEmoji on ReactionEntry {
  bool get isCustomEmoji => key.startsWith('mxc://');

  Widget get customEmojiImage =>
      MxcImage(uri: Uri.parse(key), fit: BoxFit.contain);
}
