import 'package:collection/collection.dart';
import 'package:twake_chat/config/default_power_level_member.dart';
import 'package:twake_chat/config/feed_config.dart';
import 'package:twake_chat/domain/matrix_events/event_type_rules.dart';
import 'package:twake_chat/domain/matrix_events/event_visibility_resolver.dart';
import 'package:twake_chat/data/network/extensions/file_info_extension.dart';
import 'package:twake_chat/domain/model/file_info/file_info.dart';
import 'package:twake_chat/domain/model/room/room_preview_result.dart';
import 'package:twake_chat/domain/model/search/recent_chat_model.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_stories_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/markdown_fix.dart';
import 'package:twake_chat/utils/room_status_extension.dart';
import 'package:html_unescape/html_unescape.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/markdown.dart';

/// In-memory store for files being sent, keyed by transaction ID.
///
/// Replaces `Room.sendingFilePlaceholders` which was removed in matrix SDK v7.0.
final Map<String, MatrixFile> _globalSendingFilePlaceholders = {};

extension RoomExtension on Room {
  static const _kRefreshingLastEventType = 'com.famedly.refreshing_last_event';

  bool get isFeed =>
      getState(EventTypes.RoomCreate)?.content.tryGet<String>('type') ==
      FeedConfig.roomType;

  // ignore: library_private_types_in_public_api
  Map<String, MatrixFile> get sendingFilePlaceholders =>
      _globalSendingFilePlaceholders;
  RecentChatSearchModel toRecentChatSearchModel(
    MatrixLocalizations matrixLocalizations,
  ) {
    return RecentChatSearchModel(
      id,
      displayName: getLocalizedDisplayname(matrixLocalizations),
      roomSummary: summary,
      directChatMatrixID: directChatMatrixID,
    );
  }

  bool isNotSpaceAndStoryRoom() {
    return !isSpace && !isStoryRoom;
  }

  /// True when this room can be used as a DM with [userId].
  ///
  /// Rejects clear groups (`mJoinedMemberCount > 2`), including groups that
  /// still look like DMs because `m.direct` maps [userId] onto them.
  ///
  /// When join/invite members are known, also requires [userId] among them
  /// (not only a matching `m.direct` peer), so a stale mapping to another
  /// contact's two-member room is rejected. A single known member (usually
  /// self right after create) still passes.
  ///
  /// Allows a missing [directChatMatrixID] / empty member list when the room
  /// is not a group — account data and membership may not be reflected yet.
  bool isUsableDirectChatWith(String userId) {
    final joined = summary.mJoinedMemberCount;
    if (joined != null && joined > 2) return false;
    final peer = directChatMatrixID;
    if (peer != null && peer != userId) return false;

    final members = getParticipants([Membership.join, Membership.invite]);
    if (members.isEmpty) return true;
    if (members.any((member) => member.id == userId)) return true;
    // Post-create / invite-pending: only self (or one member) known so far.
    return members.length <= 1;
  }

  bool isShowInChatList() {
    return _isDirectChatHaveMessage() || _isGroupChat();
  }

  bool _isGroupChat() {
    return !isDirectChat;
  }

  bool _isDirectChatHaveMessage() {
    return isDirectChat && _isLastEventInRoomIsMessage();
  }

  bool _isLastEventInRoomIsMessage() {
    return EventTypeRules.messageContentTypes.contains(lastEvent?.type);
  }

  Future<void> mute() async {
    await setPushRuleState(PushRuleState.mentionsOnly);
  }

  Future<void> unmute() async {
    await setPushRuleState(PushRuleState.notify);
  }

  bool get isMuted {
    return pushRuleState != PushRuleState.notify;
  }

  Future<String> storePlaceholderFileInMem({
    required FileInfo fileInfo,
    String? txid,
  }) async {
    txid ??= client.generateUniqueTransactionId();
    final matrixFile = await fileInfo.toMatrixFile();
    sendingFilePlaceholders[txid] = matrixFile;
    return txid;
  }

  bool get isInvitation {
    return membership == Membership.invite;
  }

  bool get canPinMessage {
    final currentPowerLevelsMap = getState(EventTypes.RoomPowerLevels)?.content;
    if (currentPowerLevelsMap == null) return PowerLevel(0) <= ownPowerLevel;
    return (currentPowerLevelsMap
                .tryGetMap<String, Object?>('events')
                ?.tryGet<int>(EventTypes.RoomPinnedEvents) ??
            getDefaultPowerLevel(currentPowerLevelsMap).level) <=
        ownPowerLevel.level;
  }

  bool get canSendReactions {
    final currentPowerLevelsMap = getState(EventTypes.RoomPowerLevels)?.content;
    if (currentPowerLevelsMap == null) return PowerLevel(0) <= ownPowerLevel;
    return (currentPowerLevelsMap
                .tryGetMap<String, Object?>('events')
                ?.tryGet<int>(EventTypes.Reaction) ??
            getDefaultPowerLevel(currentPowerLevelsMap).level) <=
        ownPowerLevel.level;
  }

  bool get canChangeRoomName {
    final currentPowerLevelsMap = getState(EventTypes.RoomPowerLevels)?.content;
    if (currentPowerLevelsMap == null) return PowerLevel(0) <= ownPowerLevel;
    return (currentPowerLevelsMap
                .tryGetMap<String, Object?>('events')
                ?.tryGet<int>(EventTypes.RoomName) ??
            currentPowerLevelsMap.tryGet<int>('state_default') ??
            80) <=
        ownPowerLevel.level;
  }

  bool get canChangeTopic {
    final currentPowerLevelsMap = getState(EventTypes.RoomPowerLevels)?.content;
    if (currentPowerLevelsMap == null) return PowerLevel(0) <= ownPowerLevel;
    return (currentPowerLevelsMap
                .tryGetMap<String, Object?>('events')
                ?.tryGet<int>(EventTypes.RoomTopic) ??
            currentPowerLevelsMap.tryGet<int>('state_default') ??
            80) <=
        ownPowerLevel.level;
  }

  bool get canChangeRoomAvatar {
    final currentPowerLevelsMap = getState(EventTypes.RoomPowerLevels)?.content;
    if (currentPowerLevelsMap == null) return PowerLevel(0) <= ownPowerLevel;
    return (currentPowerLevelsMap
                .tryGetMap<String, Object?>('events')
                ?.tryGet<int>(EventTypes.RoomAvatar) ??
            currentPowerLevelsMap.tryGet<int>('state_default') ??
            80) <=
        ownPowerLevel.level;
  }

  /// A room anyone can join or read is never encrypted.
  bool get isOpenToAnyone =>
      joinRules == JoinRules.public ||
      historyVisibility == HistoryVisibility.worldReadable;

  bool get canEnableEncryption {
    final currentPowerLevelsMap = getState(EventTypes.RoomPowerLevels)?.content;
    if (currentPowerLevelsMap == null) return PowerLevel(0) <= ownPowerLevel;
    return (currentPowerLevelsMap
                .tryGetMap<String, Object?>('events')
                ?.tryGet<int>(EventTypes.Encryption) ??
            currentPowerLevelsMap.tryGet<int>('state_default') ??
            80) <=
        ownPowerLevel.level;
  }

  bool get canEditChatDetails {
    return canChangeRoomName ||
        canChangeTopic ||
        canChangeRoomAvatar ||
        canEnableEncryption ||
        canChangePowerLevel ||
        canAssignRoles;
  }

  bool get canSendRedactEvent {
    final currentPowerLevelsMap = getState(EventTypes.RoomPowerLevels)?.content;
    if (currentPowerLevelsMap == null) return PowerLevel(0) <= ownPowerLevel;
    return (currentPowerLevelsMap
                .tryGetMap<String, Object?>('events')
                ?.tryGet<int>(EventTypes.Redaction) ??
            getDefaultPowerLevel(currentPowerLevelsMap).level) <=
        ownPowerLevel.level;
  }

  bool get canRedactEventSentByOther {
    if (!canSendRedactEvent) return false;
    return canRedact;
  }

  /// Returns the most recent event eligible for the chat-list "last message"
  /// preview.
  ///
  /// - [RoomPreviewFound]       — an eligible event was found.
  /// - [RoomPreviewEmpty]       — the full history was scanned (m.room.create
  ///                              reached) with no eligible event.
  /// - [RoomPreviewUnavailable] — the scan window was exhausted before
  ///                              m.room.create: history may contain eligible
  ///                              events beyond the scanned window.
  Future<RoomPreviewResult> lastEventAvailableInPreview() async {
    const previewLimit = 30;
    try {
      Event? bestSynced;
      Event? bestPending;

      final syncCandidate = lastEvent;
      if (syncCandidate != null &&
          EventVisibilityResolver.isEligibleForChatListPreviewSync(
            syncCandidate,
          )) {
        if (syncCandidate.status.isSent) {
          bestSynced = syncCandidate;
        } else {
          bestPending = syncCandidate;
        }
      }

      if (bestSynced != null) return await _previewFound(bestSynced);

      final statePreviewCandidates = client.roomPreviewLastEvents
          .map(getState)
          .whereType<Event>()
          .toList();
      for (final e in statePreviewCandidates) {
        if (await EventVisibilityResolver.isEligibleForChatListPreview(
          this,
          e,
        )) {
          if (e.status.isSent) {
            bestSynced = _newestEvent(bestSynced, e);
          } else {
            bestPending = _newestEvent(bestPending, e);
          }
        }
      }
      if (bestSynced != null) {
        final best = bestPending != null
            ? _newestEvent(bestSynced, bestPending)
            : bestSynced;
        return await _previewFound(best);
      }

      final dbEvents = await client.database.getEventList(
        this,
        limit: previewLimit,
      );
      var roomFullyScanned = false;
      for (final e in dbEvents) {
        if (e.type == EventTypes.RoomCreate) roomFullyScanned = true;
        if (await EventVisibilityResolver.isEligibleForChatListPreview(
          this,
          e,
        )) {
          if (e.status.isSent) {
            bestSynced = _newestEvent(bestSynced, e);
          } else {
            bestPending = _newestEvent(bestPending, e);
          }
        }
      }
      // Prefer the most recent confirmed event. A pending/failed event wins
      // only when it is genuinely newer (e.g. a message just sent without
      // network).
      final dbBest = bestPending != null
          ? _newestEvent(bestSynced, bestPending)
          : bestSynced;
      if (dbBest != null) {
        return await _previewFound(dbBest);
      }
      return roomFullyScanned
          ? const RoomPreviewEmpty()
          : const RoomPreviewUnavailable();
    } catch (e) {
      Logs().e('Room::lastEventAvailableInPreview: room: $id error - $e');
      return const RoomPreviewUnavailable();
    }
  }

  Future<RoomPreviewFound> _previewFound(Event event) async => RoomPreviewFound(
    event,
    seenByUsers: event.senderId == client.userID
        ? await getSeenByUsersFromStore(event)
        : const [],
  );

  /// Picks the newest of two events. At equal timestamps, prefers the
  /// non-encrypted variant (the SDK may expose the same event both encrypted
  /// and decrypted in state).
  static Event _newestEvent(Event? a, Event b) {
    if (a == null) return b;
    if (a.originServerTs == b.originServerTs) {
      return a.type == EventTypes.Encrypted ? b : a;
    }
    return a.originServerTs.millisecondsSinceEpoch >
            b.originServerTs.millisecondsSinceEpoch
        ? a
        : b;
  }

  bool get canAssignRoles {
    final currentPowerLevelsMap = getState(EventTypes.RoomPowerLevels)?.content;
    if (currentPowerLevelsMap == null) return PowerLevel(0) <= ownPowerLevel;
    return (currentPowerLevelsMap
                .tryGetMap<String, Object?>('events')
                ?.tryGet<int>(EventTypes.RoomPowerLevels) ??
            currentPowerLevelsMap.tryGet<int>('state_default') ??
            DefaultPowerLevelMember.admin.powerLevel) <=
        ownPowerLevel.level;
  }

  List<User> getAssignRolesMember() {
    final members = getParticipants();
    if (members.isEmpty) return [];
    return members.where((User member) {
      final powerLevel = member.powerLevel;
      return powerLevel >=
              PowerLevel(DefaultPowerLevelMember.moderator.powerLevel) &&
          member.membership == Membership.join;
    }).toList()..sort(
      (small, great) =>
          great.powerLevel.level.compareTo(small.powerLevel.level),
    );
  }

  List<User> getExceptionsMember() {
    final members = getParticipants();
    if (members.isEmpty) return [];
    return members.where((User member) {
      final powerLevel = member.powerLevel;
      return powerLevel <
              PowerLevel(DefaultPowerLevelMember.member.powerLevel) &&
          member.membership == Membership.join;
    }).toList()..sort(
      (small, great) =>
          great.powerLevel.level.compareTo(small.powerLevel.level),
    );
  }

  List<User> getBannedMembers() {
    final members = getParticipants([Membership.ban]);
    if (members.isEmpty) return [];
    return members..sort(
      (small, great) =>
          great.powerLevel.level.compareTo(small.powerLevel.level),
    );
  }

  List<User> getCurrentMembers() {
    final members = getParticipants([Membership.invite, Membership.join]);
    if (members.isEmpty) return [];
    return members..sort(
      (small, great) =>
          great.powerLevel.level.compareTo(small.powerLevel.level),
    );
  }

  bool canUpdateRoleInRoom(User user) {
    return ownPowerLevel > user.powerLevel && canAssignRoles;
  }

  bool canBanMemberInRoom(User user) {
    return ownPowerLevel > user.powerLevel && canBan;
  }

  Stream get powerLevelsChanged => client.onSync.stream.where(
    (e) =>
        (e.rooms?.join?.containsKey(id) ?? false) &&
        ((e.rooms!.join![id]?.timeline?.events?.any(
                  (s) => s.type == EventTypes.RoomPowerLevels,
                ) ??
                false) ||
            (e.rooms!.join![id]?.timeline?.events?.any(
                  (s) => s.type == EventTypes.RoomMember,
                ) ??
                false)),
  );

  /// Get the default power level for users in the room
  ///
  int getUserDefaultLevel() {
    const usersDefaultKey = 'users_default';

    return getState(
          EventTypes.RoomPowerLevels,
        )?.content.tryGet<int>(usersDefaultKey) ??
        DefaultPowerLevelMember.guest.powerLevel;
  }

  bool get canTransferOwnership {
    return ownPowerLevel >=
            PowerLevel(DefaultPowerLevelMember.owner.powerLevel) &&
        canAssignRoles &&
        !hasPermanentCreatorPower(client.userID);
  }

  /// Since room version 12 (MSC4289) the creators hold an unbounded power
  /// level: they cannot be listed in `users`, so they cannot be demoted.
  bool hasPermanentCreatorPower(String? userId) {
    if (userId == null) return false;
    final create = getState(EventTypes.RoomCreate);
    if (create == null) return false;
    final version = int.tryParse(
      create.content.tryGet<String>('room_version') ?? '',
    );
    if (version == null || version < 12) return false;
    final additionalCreators =
        create.content.tryGetList<String>('additional_creators') ?? const [];
    return create.senderId == userId || additionalCreators.contains(userId);
  }

  User get ownUser {
    return getParticipants().firstWhere((user) => user.id == client.userID);
  }

  bool get canReportContent => membership.isJoin;

  /// Latest real event timestamp, ignoring the SDK's internal
  /// `com.famedly.refreshing_last_event` placeholder which carries a synthetic
  /// date (the sync date) that has no meaning for users.
  DateTime get realLatestEventTime {
    final last = lastEvent;
    if (last == null || last.type == _kRefreshingLastEventType) {
      final createEvent = getState(EventTypes.RoomCreate);
      if (createEvent is Event) return createEvent.originServerTs;
      return latestEventReceivedTime;
    }
    return last.originServerTs;
  }

  Map<String, dynamic> getEventContentFromMsgText({
    required String message,
    bool parseMarkdown = true,
    String msgtype = MessageTypes.Text,
  }) {
    final event = <String, dynamic>{'msgtype': msgtype, 'body': message};
    if (parseMarkdown) {
      var html = markdown(
        lineByLineMarkdown(message),
        getEmotePacks: () => getImagePacksFlat(ImagePackUsage.emoticon),
        getMention: getMention,
      );

      html = fixDoubleEncodedAutolinks(
        fixDoubleEncodedCodeBlocks(html),
        source: message,
      );

      final formatText = event['body']
          .toString()
          .trim()
          .replaceAll(RegExp(r'(<br />)+$'), '')
          .convertLinebreaksToBr('pre')
          .replaceAll(RegExp(r'<br />\n?'), '\n');

      // if the decoded html is the same as the body, there is no need in sending a formatted message
      if (HtmlUnescape().convert(html.replaceAll(RegExp(r'<br />\n?'), '\n')) !=
          formatText) {
        event['format'] = 'org.matrix.custom.html';
        event['formatted_body'] = html;
      }
    }
    return event;
  }

  // Room.sendTextEvent without commands, with the app's markdown.
  Future<String?> sendMarkdownTextEvent(
    String message, {
    String? txid,
    Event? inReplyTo,
    String? editEventId,
    String? threadRootEventId,
    String? threadLastEventId,
  }) {
    final mentions = _mentionsOf(message, inReplyTo);
    return sendEvent(
      {
        ...getEventContentFromMsgText(message: message),
        if (mentions != null) 'm.mentions': mentions,
      },
      txid: txid,
      inReplyTo: inReplyTo,
      editEventId: editEventId,
      threadRootEventId: threadRootEventId,
      threadLastEventId: threadLastEventId,
    );
  }

  Map<String, Object>? _mentionsOf(String message, Event? inReplyTo) {
    final potentialMentions = message
        .split('@')
        .skip(1)
        .map(
          (text) => text.startsWith('[')
              ? '@${text.split(']').first}]'
              : '@${text.split(RegExp(r'\s+')).first}',
        )
        .toList();
    final hasRoomMention = potentialMentions.remove('@room');
    final userIds =
        potentialMentions
            .map(
              (mention) => mention.isValidMatrixIdStrict()
                  ? mention
                  : getMention(mention),
            )
            .nonNulls
            .toSet()
          ..remove(client.userID);
    if (inReplyTo != null) userIds.add(inReplyTo.senderId);
    if (!hasRoomMention && userIds.isEmpty) return null;
    return {
      if (hasRoomMention) 'room': true,
      if (userIds.isNotEmpty) 'user_ids': userIds.toList(),
    };
  }
}

extension NullableRoomExtension on Room? {
  bool canSelectToInvite(String? matrixId) {
    if (this == null) return true;
    if (this!.canBan) return true;
    return this!.getBannedMembers().none((u) => u.id == matrixId);
  }
}

extension SortByPowerLevel on List<User> {
  List<User> sortByPowerLevel() {
    final newList = [...this];
    newList.sort((a, b) => b.powerLevel.level.compareTo(a.powerLevel.level));
    return newList;
  }
}

extension on String {
  String convertLinebreaksToBr(
    String tagName, {
    bool exclude = false,
    String replaceWith = '<br/>',
  }) {
    final parts = split('$tagName>');
    var convertLinebreaks = exclude;
    for (var i = 0; i < parts.length; i++) {
      if (convertLinebreaks) parts[i] = parts[i].replaceAll('\n', replaceWith);
      convertLinebreaks = !convertLinebreaks;
    }
    return parts.join('$tagName>');
  }
}
