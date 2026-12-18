import 'package:twake_chat/domain/model/thread/thread_ref.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/data/datasource_impl/call/call_ring_tracker.dart';
import 'package:twake_chat/data/model/push/twake_local_notification_payload.dart';
import 'package:twake_chat/domain/matrix_events/call_event_types.dart';
import 'package:twake_chat/domain/model/extensions/push/push_notification_extension.dart';
import 'package:twake_chat/utils/call_ring_notification.dart';
import 'package:twake_chat/utils/client_manager.dart';
import 'package:twake_chat/utils/logging/sentry_tracked_events.dart';
import 'package:twake_chat/utils/logging/transient_error.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/room_text_content_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/push_decrypt_retry.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';
import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The SDK throws a bare Exception with this text when the event is redacted
// or not visible to the user.
bool _isExpectedPushFailure(Object e) =>
    isTransientNetworkError(e) ||
    e.toString() ==
        'Exception: Unable to find event for this push notification!';

Future<void> pushHelper(
  PushNotification notification, {
  Client? client,
  L10n? l10n,
  String? activeRoomId,
  ({String roomId, String threadRootId})? activeThread,
  void Function(NotificationResponse?)? onSelectNotification,
}) async {
  try {
    PushNotificationExtensions().validate(notification);
    await _tryPushHelper(
      notification,
      client: client,
      l10n: l10n,
      activeRoomId: activeRoomId,
      activeThread: activeThread,
      onSelectNotification: onSelectNotification,
    );
  } catch (e, s) {
    Logs().wtf('Push Helper has crashed!', e, s);
    await _showFallbackNotification(
      notification,
      client: client,
      l10n: l10n,
      onSelectNotification: onSelectNotification,
    );
    rethrow;
  }
}

// Null outside the root isolate (the push may run in a background one): the
// plugin cannot register a callback there and would crash on a null handle.
DidReceiveBackgroundNotificationResponseCallback?
get _backgroundActionCallback =>
    PluginUtilities.getCallbackHandle(onCallRingNotificationAction) == null
    ? null
    : onCallRingNotificationAction;

// iOS refuses to post once the user turned the notifications off.
const _iosNotificationsDenied = 'Error 2003';

Future<void> _showUnlessDenied(Future<void> shown) async {
  try {
    await shown;
  } on PlatformException catch (e) {
    if (e.code != _iosNotificationsDenied) rethrow;
    Logs().i('[Push] Notifications are not allowed: not shown');
  }
}

/// Shown when the event of the push cannot be read: it may not be encrypted.
Future<void> _showFallbackNotification(
  PushNotification notification, {
  Client? client,
  L10n? l10n,
  void Function(NotificationResponse?)? onSelectNotification,
}) async {
  // Initialise the plugin. app_icon needs to be a added as a drawable resource to the Android head project
  final flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
  await flutterLocalNotificationsPlugin.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('notifications_icon'),
      iOS: DarwinInitializationSettings(),
    ),
    onDidReceiveNotificationResponse: onSelectNotification,
    onDidReceiveBackgroundNotificationResponse: _backgroundActionCallback,
  );

  l10n ??= lookupL10n(const Locale('en'));
  final roomId = notification.roomId;
  final hasRoom = roomId != null && roomId.startsWith('!');
  Room? room;
  if (client != null && hasRoom) {
    try {
      room =
          client.getRoomById(roomId) ??
          await client.database.getSingleRoom(client, roomId);
    } catch (e, s) {
      Logs().w('[Push] Unable to read the room of the push', e, s);
    }
  }
  await _showUnlessDenied(
    flutterLocalNotificationsPlugin.show(
      hasRoom ? await mapRoomIdToInt(roomId) : 0,
      room?.getLocalizedDisplayname(MatrixLocals(l10n)) ?? l10n.newMessage,
      l10n.openAppToReadMessages,
      NotificationDetails(
        iOS: const DarwinNotificationDetails(),
        android: AndroidNotificationDetails(
          AppConfig.pushNotificationsChannelId,
          AppConfig.pushNotificationsChannelName,
          channelDescription: AppConfig.pushNotificationsChannelDescription,
          number: notification.counts?.unread,
          ticker: l10n.unreadChats(notification.counts?.unread ?? 1),
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
      payload: hasRoom
          ? jsonEncode(
              TwakeLocalNotificationPayload(
                roomId: roomId,
                receiverId: client?.userID,
                eventId: notification.eventId,
              ).toJson(),
            )
          : null,
    ),
  );
}

// FCM gives a push "several seconds" (10 s in its samples): two short fetches fit.
@visibleForTesting
({Duration budget, Duration timeout, Duration retryDelay}) pushFetchTiming = (
  budget: const Duration(seconds: 9),
  timeout: const Duration(seconds: 4),
  retryDelay: const Duration(seconds: 1),
);

/// Each attempt reads the local store first: a sync may have brought the event.
Future<Event?> _fetchPushEvent(
  Client client,
  PushNotification notification, {
  required bool storeInDatabase,
}) async {
  final (:budget, :timeout, :retryDelay) = pushFetchTiming;
  final elapsed = Stopwatch()..start();
  while (true) {
    try {
      // An attempt chains several requests, some without a timeout.
      return await client
          .getEventByPushNotification(
            notification,
            storeInDatabase: storeInDatabase,
            timeoutForServerRequests: timeout,
          )
          .timeout(budget - elapsed.elapsed);
    } catch (e) {
      final isNetworkError =
          e is TimeoutException ||
          e is http.ClientException ||
          e is IOException;
      if (!isNetworkError || elapsed.elapsed + retryDelay >= budget) {
        rethrow;
      }
      Logs().w('[Push] Unable to fetch the event, retrying', e);
      await Future.delayed(retryDelay);
    }
  }
}

Future<void> _tryPushHelper(
  PushNotification notification, {
  Client? client,
  L10n? l10n,
  String? activeRoomId,
  ({String roomId, String threadRootId})? activeThread,
  void Function(NotificationResponse?)? onSelectNotification,
}) async {
  final sincePush = Stopwatch()..start();
  final isBackgroundMessage = client == null;
  if (client != null && !client.isLogged()) {
    // A client kept for its pending removal cannot fetch the event.
    Logs().v('Push client is logged out. Stop push helper here.');
    return;
  }
  Logs().v(
    'Push helper has been started (background=$isBackgroundMessage).',
    notification.toJson(),
  );

  // Initialise the plugin. app_icon needs to be a added as a drawable resource to the Android head project
  final flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
  await flutterLocalNotificationsPlugin.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('notifications_icon'),
      iOS: DarwinInitializationSettings(),
    ),
    onDidReceiveNotificationResponse: onSelectNotification,
    onDidReceiveBackgroundNotificationResponse: _backgroundActionCallback,
  );

  if (client == null) {
    client = await ClientManager.firstLoggedIn(
      await ClientManager.getClients(initialize: false),
    );
    if (client == null) {
      Logs().v('No logged-in client for the push. Stop push helper here.');
      return;
    }
  }
  final Event? fetched;
  try {
    fetched = await _fetchPushEvent(
      client,
      notification,
      storeInDatabase: isBackgroundMessage,
    );
  } catch (e, s) {
    // The room on screen is read live: a failed fetch must not raise the
    // fallback notification for it.
    if (!isBackgroundMessage &&
        client.syncPresence == null &&
        activeRoomId != null &&
        activeRoomId == notification.roomId) {
      Logs().v('Room is in foreground and the event failed. Stop push helper.');
      return;
    }
    if (_isExpectedPushFailure(e)) {
      Logs().w('[Push] The event of the push is not readable', e, s);
    } else {
      Logs().w(SentryTrackedEvents.pushEventFetchFailed.message, e, s);
    }
    await _showFallbackNotification(
      notification,
      client: client,
      l10n: l10n,
      onSelectNotification: onSelectNotification,
    );
    return;
  }

  if (fetched == null) {
    Logs().v('Notification is a clearing indicator.');
    if (notification.counts?.unread == 0) {
      if (notification.counts == null || notification.counts?.unread == 0) {
        await flutterLocalNotificationsPlugin.cancelAll();
        final store = await SharedPreferences.getInstance();
        await store.setString(
          SettingKeys.notificationCurrentIds,
          json.encode({}),
        );
      }
    }
    return;
  }
  final event = fetched;
  Logs().v('Push helper got notification event of type ${event.type}.');

  // Foreground: the room on screen is read live, except its thread replies
  // (they sit in another screen); a thread reply follows the thread rule,
  // which also skips the thread on screen. The thread is known from the
  // event (m.relates_to stays in clear). Outside the foreground the server
  // push decides: a muted thread is a server push rule, an unfollowed one
  // is filtered here, in the foreground only.
  if (!isBackgroundMessage && client.syncPresence == null) {
    final threadRootId = ThreadRules.threadRootOf(event);
    if (threadRootId == null) {
      if (activeRoomId != null && activeRoomId == notification.roomId) {
        Logs().v('Room is in foreground. Stop push helper here.');
        return;
      }
    } else if (!await ThreadRules.shouldNotifyThreadReply(
      event,
      pushActions: client.pushruleEvaluator.match(event),
      followed: client.threadUnread?.followOnceKnown(
        ThreadRef(event.room.id, threadRootId),
      ),
      choice: client.threadUnread?.prefOf(
        ThreadRef(event.room.id, threadRootId),
      ),
      activeThread: activeThread,
    )) {
      Logs().v('Thread reply is read live or not followed. Stop push helper.');
      return;
    }
  }

  if (event.type.startsWith('m.call')) {
    // make sure bg sync is on (needed to update hold, unhold events)
    // prevent over write from app life cycle change
    client.backgroundSync = true;
  }

  if (event.type == EventTypes.CallHangup) {
    client.backgroundSync = false;
  }

  if (CallEventTypes.isCallStarted(event.type, event.content)) {
    if (CallEventTypes.mentionsOnlyOthers(event.content, client.userID!)) {
      Logs().v('Call started for other people only. Do not display.');
      return;
    }
    l10n ??= await L10n.delegate.load(PlatformDispatcher.instance.locale);
    await _showNotification(
      flutterLocalNotificationsPlugin,
      event,
      notification,
      l10n,
      body: _callStartedText(event, l10n),
    );
    return;
  }

  if (CallEventTypes.isCallEvent(event.type)) {
    bool ringsHere() => CallRingNotification.ringsFromPush(
      isBackgroundMessage: isBackgroundMessage,
      lifecycle: WidgetsBinding.instance.lifecycleState,
    );
    final ring = ringsHere() ? CallRingTracker.ringFor(event, client) : null;
    if (!PlatformInfos.isAndroid || ring == null) {
      Logs().v('Push message is a call event. Do not display.');
      return;
    }
    if (!await CallRingTracker.stillRings(event, client) || !ringsHere()) {
      Logs().v('The call of the push rings no more here. Do not display.');
      return;
    }
    l10n ??= await L10n.delegate.load(PlatformDispatcher.instance.locale);
    final shown = await CallRingNotification.show(
      flutterLocalNotificationsPlugin,
      ring,
      receiverId: client.userID!,
      l10n: l10n,
    );
    if (shown) {
      await CallRingNotification.markNotified(
        await SharedPreferences.getInstance(),
      );
    }
    return;
  }

  l10n ??= await L10n.delegate.load(PlatformDispatcher.instance.locale);

  final sessionId = event.content.tryGet<String>('session_id');
  final encryption = client.encryption;
  // getEventByPushNotification already tried to decrypt: the key is missing.
  final waitsForKey =
      event.type == EventTypes.Encrypted &&
      sessionId != null &&
      encryption != null;

  // The silent flag is in the encrypted content: alert once it is known.
  await _showNotification(
    flutterLocalNotificationsPlugin,
    event,
    notification,
    l10n,
    holdAlert: waitsForKey,
  );

  if (waitsForKey) {
    // The generic notification is shown: a failure below must not show
    // another one from pushHelper's catch.
    var waiting = true;
    try {
      // A paused app does not sync: keep syncing while the room key is
      // awaited. This reuses the running sync when there is one.
      if (!isBackgroundMessage) {
        unawaited(
          Future(() async {
            while (waiting) {
              await event.room.client.oneShotSync(timeout: _roomKeySyncTimeout);
            }
          }).catchError(
            (e) => Logs().w('[Push] Sync for the room key failed', e),
          ),
        );
      }
      // The room key may arrive just after the push: retry for a few seconds
      // and replace the generic notification once the event can be decrypted.
      final decrypted = await retryUntil<Event>(
        () async {
          final e = await encryption.decryptRoomEvent(event);
          return e.type == EventTypes.Encrypted ? null : e;
        },
        client.onSync.stream,
        timeout: _remaining(pushRoomKeyTimeout, sincePush.elapsed),
        kick: Future(
          () => encryption.keyManager.maybeAutoRequest(
            event.room.id,
            sessionId,
            event.content.tryGet<String>('sender_key'),
            awaitRequest: true,
          ),
        ),
      );
      await _showNotification(
        flutterLocalNotificationsPlugin,
        decrypted != null && !CallEventTypes.isCallEvent(decrypted.type)
            ? decrypted
            : event,
        notification,
        l10n,
        replace: true,
      );
    } catch (e, s) {
      Logs().w('[Push] Unable to show the decrypted notification', e, s);
      // The generic notification is still silent.
      await _showNotification(
        flutterLocalNotificationsPlugin,
        event,
        notification,
        l10n,
        replace: true,
      ).catchError(
        (e, s) => Logs().w('[Push] Unable to alert the notification', e, s),
      );
    } finally {
      waiting = false;
    }
  }
  Logs().v('Push helper has been completed!');
}

/// Counted from the arrival of the push: the process may not outlive the
/// time FCM gives it.
@visibleForTesting
Duration pushRoomKeyTimeout = const Duration(seconds: 8);

Duration _remaining(Duration timeout, Duration elapsed) =>
    elapsed >= timeout ? Duration.zero : timeout - elapsed;

const _roomKeySyncTimeout = Duration(seconds: 2);

/// « Alice started a call », or « Alice started a call in General » in a group.
String _callStartedText(Event event, L10n l10n) {
  final sender = event.senderFromMemoryOrFallback.calcDisplayname();
  final room = event.room;
  return room.isDirectChat
      ? l10n.startedACall(sender)
      : l10n.startedACallIn(
          sender,
          room.getLocalizedDisplayname(MatrixLocals(l10n)),
        );
}

/// Chains the shows: each one reads the active messaging style and writes it
/// back, so two pushes of a room must not interleave.
Future<void> _showQueue = Future.value();

Future<void> _showNotification(
  FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin,
  Event event,
  PushNotification notification,
  L10n l10n, {
  bool replace = false,
  bool holdAlert = false,
  String? body,
}) {
  final shown = _showQueue.then(
    (_) => _showNotificationNow(
      flutterLocalNotificationsPlugin,
      event,
      notification,
      l10n,
      replace: replace,
      holdAlert: holdAlert,
      body: body,
    ),
  );
  _showQueue = shown.catchError((_) {});
  return shown;
}

Future<void> _showNotificationNow(
  FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin,
  Event event,
  PushNotification notification,
  L10n l10n, {
  bool replace = false,
  bool holdAlert = false,
  String? body,
}) async {
  final client = event.room.client;
  final silent = holdAlert || event.isSilent;
  final matrixLocals = MatrixLocals(l10n);

  body ??= event.type == EventTypes.Encrypted
      ? l10n.newMessageInTwake
      : await event.calcLocalizedBody(
          matrixLocals,
          plaintextBody: true,
          withSenderNamePrefix: false,
          hideReply: true,
          hideEdit: true,
          removeMarkdown: true,
        );

  // The person object for the android message style notification
  final avatar = event.room.avatar
      ?.getThumbnail(client, width: 126, height: 126)
      .toString();
  File? avatarFile;
  try {
    avatarFile = avatar == null
        ? null
        : await DefaultCacheManager().getSingleFile(avatar);
  } catch (e, s) {
    Logs().e('Unable to get avatar picture', e, s);
  }

  final id = await mapRoomIdToInt(event.room.id);

  // Dismissed meanwhile, or cleared by opening the room: do not show it again.
  if (replace && PlatformInfos.isIOS) {
    final active = await flutterLocalNotificationsPlugin
        .getActiveNotifications();
    if (!active.any((n) => n.id == id)) return;
  }

  // Show notification
  final newMessage = Message(
    body,
    event.originServerTs,
    Person(
      name: event.senderFromMemoryOrFallback.calcDisplayname(),
      icon: avatarFile == null
          ? null
          : BitmapFilePathAndroidIcon(avatarFile.path),
    ),
  );

  final messagingStyleInformation = PlatformInfos.isAndroid
      ? await AndroidFlutterLocalNotificationsPlugin()
            .getActiveNotificationMessagingStyle(id)
      : null;
  if (replace && PlatformInfos.isAndroid) {
    // Replace this event's generic message. If the user dismissed the
    // notification meanwhile, it is gone: do not show it again.
    final messages = messagingStyleInformation?.messages;
    final index =
        messages?.lastIndexWhere(
          (m) =>
              m.timestamp.millisecondsSinceEpoch ==
                  event.originServerTs.millisecondsSinceEpoch &&
              m.text == l10n.newMessageInTwake,
        ) ??
        -1;
    if (index < 0) return;
    messages![index] = newMessage;
  } else {
    messagingStyleInformation?.messages?.add(newMessage);
  }

  final androidPlatformChannelSpecifics = AndroidNotificationDetails(
    AppConfig.pushNotificationsChannelId,
    AppConfig.pushNotificationsChannelName,
    channelDescription: AppConfig.pushNotificationsChannelDescription,
    number: notification.counts?.unread,
    styleInformation:
        messagingStyleInformation ??
        MessagingStyleInformation(
          Person(name: event.room.client.userID),
          conversationTitle: event.room.getLocalizedDisplayname(
            MatrixLocals(l10n),
          ),
          groupConversation: !event.room.isDirectChat,
          messages: [newMessage],
        ),
    ticker: l10n.unreadChats(notification.counts?.unread ?? 1),
    importance: Importance.max,
    priority: Priority.high,
    silent: silent,
    groupKey: event.room.id,
  );
  final iOSPlatformChannelSpecifics = DarwinNotificationDetails(
    presentSound: !silent,
  );
  final platformChannelSpecifics = NotificationDetails(
    android: androidPlatformChannelSpecifics,
    iOS: iOSPlatformChannelSpecifics,
  );

  final receiverId = event.room.client.userID;

  await _showUnlessDenied(
    flutterLocalNotificationsPlugin.show(
      id,
      event.room.getLocalizedDisplayname(MatrixLocals(l10n)),
      body,
      platformChannelSpecifics,
      payload: jsonEncode({
        'room_id': event.roomId,
        'receiver_id': receiverId,
        'event_id': event.eventId,
        if (ThreadRules.threadRootOf(event) case final rootId?)
          'thread_root_id': rootId,
      }),
    ),
  );
}

/// Workaround for the problem that local notification IDs must be int but we
/// sort by [roomId] which is a String. To make sure that we don't have duplicated
/// IDs we map the [roomId] to a number and store this number.
Future<int> mapRoomIdToInt(String roomId) async {
  final store = await SharedPreferences.getInstance();
  final idMap = Map<String, int>.from(
    jsonDecode(store.getString(SettingKeys.notificationCurrentIds) ?? '{}'),
  );
  int? currentInt;
  try {
    currentInt = idMap[roomId];
  } catch (_) {
    currentInt = null;
  }
  if (currentInt != null) {
    return currentInt;
  }
  var nCurrentInt = 0;
  while (idMap.values.contains(nCurrentInt)) {
    nCurrentInt++;
  }
  idMap[roomId] = nCurrentInt;
  await store.setString(SettingKeys.notificationCurrentIds, json.encode(idMap));
  return nCurrentInt;
}
