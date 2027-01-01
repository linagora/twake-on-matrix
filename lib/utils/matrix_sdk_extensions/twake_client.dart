import 'package:twake_chat/utils/matrix_sdk_extensions/client_presence_extension.dart';
import 'package:twake_chat/domain/model/thread/thread_prefs.dart';
import 'package:twake_chat/data/presence/datasources_impl/status_preset_store.dart';
import 'package:twake_chat/data/thread/models/sync_thread_counts.dart';
import 'package:twake_chat/domain/model/thread/thread_unread_state.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/domain/keychain_sharing/keychain_sharing_manager.dart';
import 'package:twake_chat/data/private_receipts/models/private_receipts_content.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_pending_sends_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/last_sync_outcome.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_relation_extension.dart';
import 'package:twake_chat/domain/model/thread/thread_resolved.dart';
import 'package:twake_chat/domain/model/thread/thread_unread.dart';
import 'package:twake_chat/utils/thread_unread/thread_prefs_local_writes.dart';
import 'package:twake_chat/utils/activity/activity_reactions_store.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/matrix_events/poll_event_types.dart';

/// Top-level function for native isolate-based sync response parsing.
/// Returns a fully constructed [SyncUpdate] since Dart isolates can
/// transfer complex objects without serialization overhead, with the
/// per-thread counters the SDK does not parse.
(SyncUpdate, Map<String, Map<String, ThreadCounts>>) _parseSyncResponseNative(
  Uint8List responseBody,
) {
  final responseString = utf8.decode(responseBody);
  final json = jsonDecode(responseString) as Map<String, Object?>;
  return (SyncUpdate.fromJson(json), parseSyncUnreadThreadNotifications(json));
}

/// A [Client] subclass that offloads the heavy JSON parsing of `/sync`
/// responses to a background isolate.
///
/// The entire parsing pipeline (`utf8.decode` + `jsonDecode` +
/// `SyncUpdate.fromJson`) runs in a background isolate via `compute()`.
///
/// ## Maintenance notice
///
/// This override replicates the HTTP request logic from the generated
/// `Api.sync()` in `matrix_api_lite`. If the upstream SDK changes the
/// sync endpoint (new parameters, headers, or path), this override must
/// be updated accordingly. When upgrading the `matrix` SDK dependency,
/// compare the generated `Api.sync()` signature and body with this
/// implementation.
// Validated against matrix SDK 13.0.0 (Api.sync signature unchanged)
class TwakeClient extends Client
    implements
        ThreadUnreadStoreOwner,
        ActivityReactionsStoreOwner,
        TransactionIdsOfThisRun,
        LastSyncOutcome {
  // TODO: [transitional] #3599
  @override
  late final ThreadUnreadStore threadUnread = ThreadUnreadStore(
    client: this,
    writes: threadPrefsWrites,
  );

  /// The reactions of the others to the messages of the user, for the
  /// Activity tab.
  // TODO: [transitional] #3599
  @override
  late final ActivityReactionsStore activityReactions = ActivityReactionsStore(
    this,
  );

  Map<String, Object?>? _directChatsContent;
  Map<String, List<String>> _directChats = const {};

  /// The SDK copies the whole map at each read, and a row of the chat list
  /// reads it several times. A sync replaces the content, never edits it.
  @override
  Map<String, List<String>> get directChats {
    final content = accountData['m.direct']?.content;
    if (!identical(content, _directChatsContent)) {
      _directChatsContent = content;
      _directChats = Map.unmodifiable(
        super.directChats.map(
          (userId, roomIds) =>
              MapEntry(userId, List<String>.unmodifiable(roomIds)),
        ),
      );
    }
    return _directChats;
  }

  /// The thread choices written here, until the sync echoes them.
  final threadPrefsWrites = ThreadPrefsLocalWrites();

  /// Sends of a cleared session: the SDK keeps retrying them, and the next
  /// login reuses this client.
  final Set<String> _txidsOfClearedSessions = {};
  bool _isClearing = false;
  bool _signedOut = false;

  static const _revokedToken = {
    SessionClearReason.unknownToken,
    SessionClearReason.softLogoutRefreshFailed,
  };

  final Set<String> _txidsOfThisRun = {};
  bool _recordsTxidsOfThisRun = true;

  @override
  bool lastSyncFailedOffline = false;

  /// Thread counters parsed with a sync, held until the SDK has handled it.
  final _pendingThreadCounts =
      Expando<Map<String, Map<String, ThreadCounts>>>();

  TwakeClient(
    super.clientName, {
    required super.database,
    super.legacyDatabaseBuilder,
    super.verificationMethods,
    super.httpClient,
    super.importantStateEvents,
    super.roomPreviewLastEvents,
    super.pinUnreadRooms,
    super.pinInvitedRooms,
    super.requestHistoryOnLimitedTimeline = true,
    super.supportedLoginTypes,
    super.mxidLocalPartFallback,
    super.formatLocalpart,
    super.nativeImplementations,
    super.logLevel,
    super.syncFilter,
    super.defaultNetworkRequestTimeout,
    super.sendTimelineEventTimeout,
    super.customImageResizer,
    super.shareKeysWith,
    super.enableDehydratedDevices,
    super.receiptsPublicByDefault,
    super.onSoftLogout,
    super.typingIndicatorTimeout,
    super.convertLinebreaksInFormatting,
  }) {
    // Kept for a partial room: a thread resolved elsewhere shows at startup.
    importantStateEvents.add(threadResolvedStateType);
    unawaited(threadUnread.restore());
    onSyncStatus.stream.listen((update) {
      lastSyncFailedOffline =
          syncFailedOffline(update) ?? lastSyncFailedOffline;
    });
    // The SDK emits onSync once it has handled the sync: the thread counters
    // then land with the room counters and receipts, and a failed sync never
    // applies them.
    onSync.stream.listen((update) {
      if (!AppConfig.threadsEnabled) return;
      final counts = _pendingThreadCounts[update];
      final left = update.rooms?.leave?.keys ?? const <String>[];
      if (counts != null || left.isNotEmpty) {
        threadUnread.apply(
          SyncThreadUpdate(counts: counts ?? const {}, leftRoomIds: left),
        );
      }
      if (_hasThreadPrefs(update)) {
        threadPrefsWrites.supersededBy(
          accountData[threadPrefsAccountDataType]?.content,
        );
        threadUnread.refreshPrefs();
      }
    });
    // The choices stored on the device apply before the first sync.
    onLoginStateChanged.stream
        .where((state) => state == LoginState.loggedIn)
        .listen((_) {
          _signedOut = false;
          // Loaded already when the app waited for it; else when it ends.
          threadUnread.refreshPrefs();
          super.accountDataLoading
              ?.then((_) => threadUnread.refreshPrefs())
              .ignore();
        });
    // A thread resolved elsewhere redraws its card, in any section of a sync.
    onRoomState.stream
        .where((update) => update.state.type == threadResolvedStateType)
        .listen((_) => threadUnread.refreshResolved());
    // Thread replies are remembered (they lose their relation once deleted),
    // the user's own make the thread followed (in the store); the messages of
    // the main timeline tell the room has new ones under a thread reply. A
    // gap filled by requestHistory comes on onHistoryEvent. A local echo
    // (sending, error) is neither: only the synced event counts.
    void onSeenEvent(Event event) {
      if (!AppConfig.threadsEnabled || !event.status.isSynced) return;
      if (event.threadRootId == null) {
        threadUnread.rememberMainTimelineEvent(event);
      } else {
        threadUnread.rememberThreadReply(event);
      }
    }

    onTimelineEvent.stream.listen(onSeenEvent);
    onHistoryEvent.stream.listen(onSeenEvent);
    onTimelineEvent.stream.listen((event) {
      if (AppConfig.threadsEnabled) activityReactions.see(event);
    });
    onHistoryEvent.stream.listen((event) {
      if (AppConfig.threadsEnabled) activityReactions.see(event, live: false);
    });

    roomPreviewLastEvents
      ..removeWhere(CallEventTypes.isCallEvent)
      ..add(CallEventTypes.callLine)
      ..add(RtcNotificationContent.eventType)
      ..add(CallEventTypes.callNotify)
      ..addAll(PollEventTypes.starts);
  }

  static bool _hasThreadPrefs(SyncUpdate update) =>
      update.accountData?.any(
        (data) => data.type == threadPrefsAccountDataType,
      ) ??
      false;

  @override
  Future<void> logout() {
    _signedOut = true;
    return super.logout();
  }

  /// Logs this account's notification device out and removes its recovery
  /// key first: the SDK forgets the user in `clear`, also when the server
  /// invalidated the session.
  @override
  Future<void> clear({
    SessionClearReason reason = SessionClearReason.unspecified,
  }) async {
    if (_signedOut && _revokedToken.contains(reason)) return;
    final id = userID;
    _isClearing = true;
    _txidsOfClearedSessions.addAll(
      rooms.expand((room) => room.sendingQueueEventsByTxId),
    );
    // The next login resumes its pending sends again.
    _recordsTxidsOfThisRun = true;
    // Never let the notification cleanup keep the app session alive.
    await KeychainSharingManager.logoutNotificationSession(this)
        .timeout(const Duration(seconds: 10))
        .catchError(
          (e, s) => Logs().w('Unable to log the NSE device out', e, s),
        );
    await KeychainSharingManager.deleteRecoveryKey(userId: userID);
    threadPrefsWrites.clear();
    activityReactions.clear();
    await threadUnread.clear();
    try {
      return await super.clear(reason: reason);
    } finally {
      // After the SDK dropped the access token: a sync callback still running
      // cannot write the entry back (it reads the token from the client).
      _isClearing = false;
      if (id != null) await KeychainSharingManager.deleteHttpSession(id);
    }
  }

  bool get _receiptsPrivate => const PrivateReceiptsContent().read(
    accountData[PrivateReceiptsContent.type]?.content,
  );

  @override
  Future<void> postReceipt(
    String roomId,
    ReceiptType receiptType,
    String eventId, {
    String? threadId,
  }) {
    final hidden = receiptType == ReceiptType.mRead && _receiptsPrivate;
    return super.postReceipt(
      roomId,
      hidden ? ReceiptType.mReadPrivate : receiptType,
      eventId,
      threadId: threadId,
    );
  }

  @override
  Future<void> setReadMarker(
    String roomId, {
    String? mFullyRead,
    String? mRead,
    String? mReadPrivate,
  }) {
    final hidden = mRead != null && _receiptsPrivate;
    return super.setReadMarker(
      roomId,
      mFullyRead: mFullyRead,
      mRead: hidden ? null : mRead,
      mReadPrivate: hidden ? mReadPrivate ?? mRead : mReadPrivate,
    );
  }

  @override
  String generateUniqueTransactionId() {
    final String txid = super.generateUniqueTransactionId();
    if (_recordsTxidsOfThisRun) _txidsOfThisRun.add(txid);
    return txid;
  }

  @override
  bool isOfThisRun(String txid) => _txidsOfThisRun.contains(txid);

  @override
  void forgetTransactionIdsOfThisRun() {
    _recordsTxidsOfThisRun = false;
    _txidsOfThisRun.clear();
  }

  @override
  Future<String> sendMessage(
    String roomId,
    String eventType,
    String txnId,
    Map<String, Object?> body,
  ) {
    // Never completes: an error would make the SDK write the echo back.
    // A send admitted during or after the logout belongs to that session too.
    if (_isClearing || !isLogged() || _txidsOfClearedSessions.contains(txnId)) {
      return Completer<String>().future;
    }
    return super.sendMessage(roomId, eventType, txnId, body);
  }

  /// The SDK builds the exception from the body only: the `Retry-After` header
  /// of a rate limit would be lost.
  @override
  Never unexpectedResponse(http.BaseResponse response, Uint8List body) {
    try {
      super.unexpectedResponse(response, body);
    } on MatrixException catch (exception) {
      if (exception.error == MatrixError.M_LIMIT_EXCEEDED) {
        exception.response ??= http.Response.bytes(
          body,
          response.statusCode,
          headers: response.headers,
        );
      }
      rethrow;
    }
  }

  @override
  Future<SyncUpdate> sync({
    String? filter,
    String? since,
    bool? fullState,
    PresenceType? setPresence,
    int? timeout,
    bool? useStateAfter,
  }) async {
    await accountDataLoading;
    final presence = await syncPresenceFor(
      setPresence,
      const StatusPresetStore(),
    );
    // Build the request identically to the generated Api.sync().
    final requestUri = Uri(
      path: '_matrix/client/v3/sync',
      queryParameters: {
        if (filter != null) 'filter': filter,
        if (since != null) 'since': since,
        if (fullState != null) 'full_state': fullState.toString(),
        if (presence != null) 'set_presence': presence.name,
        if (timeout != null) 'timeout': timeout.toString(),
        if (useStateAfter != null) 'use_state_after': useStateAfter.toString(),
      },
    );
    final request = http.Request('GET', baseUri!.resolveUri(requestUri));
    request.headers['authorization'] = 'Bearer ${bearerToken!}';
    final response = await httpClient.send(request);
    final responseBody = await response.stream.toBytes();
    if (response.statusCode != 200) {
      unexpectedResponse(response, responseBody);
    }

    try {
      // Offload the entire pipeline to a background isolate.
      final (update, threadCounts) = await compute(
        _parseSyncResponseNative,
        responseBody,
      );
      _pendingThreadCounts[update] = threadCounts;
      return update;
    } catch (e) {
      // Re-throw parsing errors with context so _innerSync's catch chain
      // can distinguish them from network/connection errors.
      throw FormatException('Failed to parse /sync response: $e');
    }
  }
}
