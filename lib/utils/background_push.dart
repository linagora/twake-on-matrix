/*
 *   Famedly
 *   Copyright (C) 2020, 2021 Famedly GmbH
 *   Copyright (C) 2021 Fluffychat
 *
 *   This program is free software: you can redistribute it and/or modify
 *   it under the terms of the GNU Affero General Public License as
 *   published by the Free Software Foundation, either version 3 of the
 *   License, or (at your option) any later version.
 *
 *   This program is distributed in the hope that it will be useful,
 *   but WITHOUT ANY WARRANTY; without even the implied warranty of
 *   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 *   GNU Affero General Public License for more details.
 *
 *   You should have received a copy of the GNU Affero General Public License
 *   along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'package:twake_chat/utils/thread_unread/thread_unread_store.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fcm_shared_isolate/fcm_shared_isolate.dart';
import 'package:twake_chat/data/model/push/twake_local_notification_payload.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/keychain_sharing/keychain_sharing_manager.dart';
import 'package:twake_chat/domain/model/extensions/push/push_notification_extension.dart';
import 'package:twake_chat/domain/model/thread/thread_unread_state.dart';
import 'package:twake_chat/domain/usecase/recovery/get_recovery_words_interactor.dart';
import 'package:twake_chat/presentation/extensions/client_extension.dart';
import 'package:twake_chat/presentation/extensions/go_router_extensions.dart';
import 'package:twake_chat/utils/client_manager.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_stories_extension.dart';
import 'package:twake_chat/data/chat_backup/datasources_impl/chat_backup_datasource_impl.dart';
import 'package:twake_chat/utils/back_up_keys_before_sign_out.dart';
import 'package:twake_chat/utils/client_logout.dart';
import 'package:twake_chat/utils/icon_badge/icon_badge_updater.dart';
import 'package:twake_chat/utils/notification_account_switch.dart';
import 'package:twake_chat/utils/notification_location.dart';
import 'package:twake_chat/utils/push_helper.dart';
import 'package:twake_chat/widgets/layouts/agruments/receive_content_args.dart';
import 'package:twake_chat/widgets/layouts/agruments/switch_active_account_body_args.dart';
import 'package:twake_chat/widgets/layouts/enum/adaptive_destinations_enum.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_controller.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:twake_chat/utils/call_ring_notification.dart';
import 'package:adaptive_dialog/adaptive_dialog.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:unifiedpush/unifiedpush.dart';

import '../config/app_config.dart';
import '../config/setting_keys.dart';
import 'famedlysdk_store.dart';
import 'platform_infos.dart';

/// APN method names sent from the native iOS layer via [MethodChannel].
enum _ApnMethod {
  willPresent,
  didReceive;

  String get value {
    switch (this) {
      case _ApnMethod.willPresent:
        return 'willPresent';
      case _ApnMethod.didReceive:
        return 'didReceive';
    }
  }
}

/// Language tag sent in Matrix pusher registration (RFC 5646 / Matrix spec).
const _pusherLang = 'en';

class NoTokenException implements Exception {
  String get cause => 'Cannot get push token';
}

class BackgroundPush {
  static BackgroundPush? _instance;
  static const apnChannel = MethodChannel('twake_apn');
  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();
  Client client;
  MatrixState? _matrixState;
  String? _pushToken;

  /// The UnifiedPush endpoint of this device (Android without FCM), the push
  /// key of its pusher in place of [_pushToken].
  String? _upEndpoint;
  void Function(String errorMsg, {Uri? link})? onFcmError;
  L10n? l10n;
  Store? _store;

  Store get store => _store ??= Store();
  StreamSubscription<SyncUpdate>? onRoomSync;

  Future<void> loadLocale() async {
    final context = _matrixState?.context;
    // inspired by _lookupL10n in .dart_tool/flutter_gen/gen_l10n/l10n.dart
    l10n ??=
        (context != null ? L10n.of(context) : null) ??
        (await L10n.delegate.load(View.of(context!).platformDispatcher.locale));
  }

  bool isCurrentRoomActive(String? roomId) =>
      roomId != null && TwakeApp.router.activeRoomId?.contains(roomId) == true;

  final pendingTests = <String, Completer<void>>{};

  final dynamic fcmSharedIsolate = FcmSharedIsolate();

  DateTime? lastReceivedPush;

  bool upAction = false;

  Client? _roomSyncClient;

  /// Whether the syncs followed to clear notifications are those of [other].
  @visibleForTesting
  bool followsRoomSyncOf(Client other) => identical(_roomSyncClient, other);

  /// Follows the syncs of [client]; the account served changes with
  /// [rebind], so the listener of the one before is dropped.
  void _listenToRoomSync() {
    unawaited(onRoomSync?.cancel());
    _roomSyncClient = client;
    onRoomSync = client.onSync.stream.listen((sync) {
      final roomIds = [...?sync.rooms?.join?.keys, ...?sync.rooms?.leave?.keys];
      if (roomIds.isEmpty) return;
      _syncedRoomIds.addAll(roomIds);
      _onClearingPush();
    });
  }

  IconBadgeUpdater? _iconBadge;
  IconBadge _badge = const DeviceIconBadge();
  bool _badgeOnIos = PlatformInfos.isIOS;

  /// Replaces the icon badge and whether the platform is iOS.
  @visibleForTesting
  void useIconBadge(IconBadge badge, {required bool onIos}) {
    _badge = badge;
    _badgeOnIos = onIos;
    _bindIconBadge();
  }

  /// The updater follows the syncs of [client]; made after the client, it
  /// listens after the thread store (TwakeClient constructor), so the
  /// counters are up to date when it counts.
  void _bindIconBadge() {
    _iconBadge?.dispose();
    _iconBadge = IconBadgeUpdater(
      client: client,
      badge: _badge,
      onIos: _badgeOnIos,
    );
  }

  BackgroundPush._(this.client) {
    _bindIconBadge();
    // Clear only after a sync: unread counts are stale while sync is paused
    // in background, and a timer would cancel notifications just shown.
    _listenToRoomSync();
    if (Platform.isAndroid) {
      UnifiedPush.initialize(
        onNewEndpoint: (endpoint, i) => _newUpEndpoint(endpoint.url, i),
        onRegistrationFailed: (_, i) => _upUnregistered(i),
        onUnregistered: _upUnregistered,
        onMessage: (message, i) => _onUpMessage(message.content, i),
      );
      fcmSharedIsolate?.setListeners(
        onMessage: (message) {
          onReceiveNotification(message);
        },
      );
    } else if (Platform.isIOS) {
      apnChannel.setMethodCallHandler((call) async {
        Logs().v('[Push] Received APN call: $call');
        if (call.method == _ApnMethod.willPresent.value) {
          onReceiveNotification(call.arguments);
        } else if (call.method == _ApnMethod.didReceive.value) {
          await iOSUserSelectedNoti(call.arguments);
        }
      });
      getIosInitialNoti();
      _setupKeychainSyncForClient(client);
    }
  }

  final Map<String, StreamSubscription> _keychainSyncSubs = {};

  bool _isActiveClient(Client targetClient) =>
      _matrixState?.client.userID == targetClient.userID;

  Future<void> _syncRecoveryKeyForUserId(String userId) async {
    final result = await getIt.get<GetRecoveryWordsInteractor>().execute();
    await result.fold(
      (failure) async => Logs().d(
        '[KeychainSharing] No recovery words found to sync for $userId: $failure',
      ),
      (success) => KeychainSharingManager.saveRecoveryKey(
        userId: userId,
        recoveryKey: success.words.words,
      ),
    );
  }

  final _renewalsOffered = <(String?, String?)>{};

  /// The device's identity keys were overwritten by an older notification
  /// extension: tell the user, then log out so the next login gets a new,
  /// healthy device.
  @visibleForTesting
  Future<void> renewOverwrittenSession(Client targetClient) async {
    final context = TwakeApp.routerKey.currentContext;
    // Never log out silently: without a screen to explain it, the check
    // runs again on the next launch.
    if (context == null || !context.mounted) return;
    // A refreshed access token runs the check again.
    final session = (targetClient.userID, targetClient.deviceID);
    if (!_renewalsOffered.add(session)) return;
    final l10n = L10n.of(context)!;
    final isActive = _isActiveClient(targetClient);
    final otherAccountId = isActive ? null : targetClient.userID;
    final call = isActive
        ? ProviderScope.containerOf(
            context,
            listen: false,
          ).read(callControllerProvider.notifier)
        : null;
    await showOkAlertDialog(
      context: context,
      title: l10n.deviceIdentityRenewTitle,
      message: [?otherAccountId, l10n.deviceIdentityRenewMessage].join('\n\n'),
      okLabel: l10n.ok,
    );
    final canSignOut = await backUpKeysBeforeSignOut(
      backUp: ChatBackupDatasourceImpl(targetClient).backUpRoomKeys,
      onError: (e, s) =>
          Logs().w('[Push] Unable to back up the room keys', e, s),
      isStillNeeded: targetClient.isLogged,
      otherAccountId: otherAccountId,
    );
    if (!canSignOut) {
      // The backup ended with no screen to warn on: the next check asks again.
      if (TwakeApp.routerKey.currentContext == null) {
        _renewalsOffered.remove(session);
      }
      return;
    }
    try {
      if (identical(targetClient, client)) await removeCurrentPusher();
    } catch (e, s) {
      Logs().w('[Push] Unable to prepare the session renewal', e, s);
    }
    await call?.leaveAndWait();
    await logoutAndCleanUp(
      targetClient,
      twakeSupported: _matrixState?.twakeSupported ?? false,
    );
  }

  void _setupKeychainSyncForClient(Client targetClient) {
    String? lastAccessToken;
    bool didSyncRecoveryKey = false;

    final sub = targetClient.onSync.stream.listen((sync) async {
      final accessToken = targetClient.accessToken;
      if (accessToken == null || !targetClient.isLogged()) return;

      if (accessToken != lastAccessToken) {
        lastAccessToken = accessToken;
        await KeychainSharingManager.removeAppSession(targetClient);
        await KeychainSharingManager.saveHttpSession(targetClient);
        if (await KeychainSharingManager.isDeviceIdentityOverwritten(
          targetClient,
        )) {
          await renewOverwrittenSession(targetClient);
          return;
        }
        unawaited(
          KeychainSharingManager.removeDedicatedNotificationDevice(
            targetClient,
          ),
        );
      }

      if (!didSyncRecoveryKey && _isActiveClient(targetClient)) {
        final userId = targetClient.userID;
        if (userId != null) await _syncRecoveryKeyForUserId(userId);
        didSyncRecoveryKey = true;
      }
    });

    final userId = targetClient.userID;
    if (userId != null) {
      _keychainSyncSubs[userId]?.cancel();
      _keychainSyncSubs[userId] = sub;
    }
  }

  Future<void> cancelKeychainSyncForClient(Client targetClient) async {
    final userId = targetClient.userID;
    if (userId == null) return;
    await _keychainSyncSubs.remove(userId)?.cancel();
  }

  Future<void> syncRecoveryKeyForClient(Client targetClient) async {
    if (!PlatformInfos.isIOS) return;
    final userId = targetClient.userID;
    if (userId == null) return;
    await _syncRecoveryKeyForUserId(userId);
  }

  Future<void> _setupPusherForClient({
    required Client targetClient,
    required String gatewayUrl,
    required String token,
  }) async {
    final clientName = PlatformInfos.clientName;
    final appId = AppConfig.pushNotificationsAppId;

    final pushers =
        await targetClient.getPushers().catchError((e) {
          Logs().w(
            '[Push] Unable to request pushers for ${targetClient.userID}',
            e,
          );
          return <Pusher>[];
        }) ??
        [];

    final currentPushers = pushers.where((p) => p.pushkey == token);
    if (currentPushers.length == 1 &&
        currentPushers.first.kind == 'http' &&
        currentPushers.first.appId == appId &&
        currentPushers.first.appDisplayName == clientName &&
        currentPushers.first.deviceDisplayName == targetClient.deviceName &&
        currentPushers.first.lang == _pusherLang &&
        currentPushers.first.data.url.toString() == gatewayUrl &&
        currentPushers.first.data.format ==
            AppConfig.pushNotificationsPusherFormat) {
      Logs().i('[Push] Pusher already set for ${targetClient.userID}');
      return;
    }

    try {
      await targetClient.postPusher(
        Pusher(
          pushkey: token,
          appId: appId,
          appDisplayName: clientName,
          deviceDisplayName:
              targetClient.deviceName ?? PlatformInfos.clientName,
          lang: _pusherLang,
          data: PusherData(
            url: Uri.parse(gatewayUrl),
            format: AppConfig.pushNotificationsPusherFormat,
            additionalProperties: {
              "default_payload": {
                "aps": {
                  "mutable-content": 1,
                  "content-available": 1,
                  "badge": 1,
                  "sound": "default",
                  "alert": {"loc-key": "newMessageInTwake", "loc-args": []},
                },
                "pusher_notification_client_identifier":
                    targetClient.pusherNotificationClientIdentifier,
              },
            },
          ),
          kind: 'http',
        ),
        append: false,
      );
      Logs().i(
        '[Push] Pusher registered for additional account ${targetClient.userID}',
      );
    } catch (e, s) {
      Logs().e('[Push] Unable to set pusher for ${targetClient.userID}', e, s);
    }
  }

  Future<void> setupPushForAdditionalClient(Client additionalClient) async {
    if (!PlatformInfos.isIOS) return;

    _setupKeychainSyncForClient(additionalClient);

    final token = _pushToken;
    if (token == null) {
      Logs().w(
        '[Push] setupPushForAdditionalClient: no APN token cached yet for ${additionalClient.userID}',
      );
      return;
    }
    await _setupPusherForClient(
      targetClient: additionalClient,
      gatewayUrl: AppConfig.pushNotificationsGatewayUrl,
      token: token,
    );
  }

  /// The push keys of the pushers of this device: the FCM or APNs token, and
  /// the UnifiedPush endpoint.
  Set<String> get pushKeys => {
    if (_pushToken != null) _pushToken!,
    if (_upEndpoint != null) _upEndpoint!,
  };

  /// Whether a push key of this device is known, so that its pusher can be
  /// found (and deleted).
  bool get hasPushToken => pushKeys.isNotEmpty;

  /// The UnifiedPush endpoint now registered, or null when it is gone.
  void useUpEndpoint(String? endpoint) => _upEndpoint = endpoint;

  /// Deletes the pusher of this device for [targetClient]. A failure is thrown:
  /// a caller that cannot wait for a retry reports it and goes on.
  Future<void> removePusherForClient(Client targetClient) async {
    if (!PlatformInfos.isMobile) return;
    final keys = pushKeys;
    if (keys.isEmpty) return;

    final pushers = await targetClient.getPushers() ?? [];
    for (final pusher in pushers) {
      if (keys.contains(pusher.pushkey)) {
        await targetClient.deletePusher(pusher);
        Logs().i('[Push] Removed pusher for ${targetClient.userID}');
      }
    }
  }

  /// True once push was set up for the device of the client this service
  /// serves, until [forgetSetup].
  bool get isSetUp =>
      _setupPushDeviceId != null && _setupPushDeviceId == client.deviceID;

  /// Nobody is logged in any more: the setup of the client that left is
  /// forgotten, so [rebind] (the next login) sets push up again. The device
  /// token stays.
  void forgetSetup() => _forgetSetup();

  /// A UnifiedPush callback of the account that left also set [upAction], which
  /// would make [setupPush] skip the next account: the setup starts over.
  void _forgetSetup() {
    _setupPushDeviceId = null;
    upAction = false;
  }

  /// Serves [newClient], the first account to be logged in after a time with
  /// nobody, and sets push up for it.
  void rebind(Client newClient) {
    client = newClient;
    _bindIconBadge();
    _listenToRoomSync();
    _forgetSetup();
    if (PlatformInfos.isIOS) _setupKeychainSyncForClient(newClient);
    unawaited(setupPush());
  }

  /// The account this service serves [departed] goes away while others stay
  /// logged in: [replacement], the account that takes its place, gets the
  /// push setup, as its pusher does not exist yet. Does nothing when the
  /// service serves another account. Returns true when it rebound.
  bool rebindFrom(Client departed, Client replacement) {
    if (client != departed || departed == replacement) return false;
    rebind(replacement);
    return true;
  }

  @visibleForTesting
  static void resetForTesting() {
    unawaited(_instance?.onRoomSync?.cancel());
    _instance = null;
  }

  factory BackgroundPush.clientOnly(Client client) {
    _instance ??= BackgroundPush._(client);
    return _instance!;
  }

  factory BackgroundPush(
    MatrixState matrixState,
    Client client, {
    void Function(String errorMsg, {Uri? link})? onFcmError,
  }) {
    final instance = BackgroundPush.clientOnly(client);
    instance._matrixState = matrixState;
    instance.onFcmError = onFcmError;
    // Trigger push setup immediately once MatrixState is available.
    // ChatList.initState() calls setupPush() via backgroundPush?, but that
    // can race with initMatrix assigning backgroundPush — calling here
    // ensures cold-start notification routing is never skipped.
    unawaited(instance.setupPush());
    return instance;
  }

  Future<void> cancelNotification(String roomId) async {
    Logs().v('Cancel notification for room', roomId);
    await _loadIdMap();
    final id = idMap[roomId];
    if (id != null) await FlutterLocalNotificationsPlugin().cancel(id);

    // Workaround for app icon badge not updating
    _iconBadge?.roomOpened(RoomId(roomId));
  }

  Future<void> setupPusher({
    String? gatewayUrl,
    String? token,
    Set<String?>? oldTokens,
    bool useDeviceSpecificAppId = false,
  }) async {
    final clientName = PlatformInfos.clientName;
    oldTokens ??= <String>{};
    final pushers =
        await (client.getPushers().catchError((e) {
          Logs().w('[Push] Unable to request pushers', e);
          return <Pusher>[];
        })) ??
        [];
    var setNewPusher = false;
    // Just the plain app id, we add the .data_message suffix later
    final appId = AppConfig.pushNotificationsAppId;
    // we need the deviceAppId to remove potential legacy UP pusher
    var deviceAppId = '$appId.${client.deviceID}';
    // appId may only be up to 64 chars as per spec
    if (deviceAppId.length > 64) {
      deviceAppId = deviceAppId.substring(0, 64);
    }
    final thisAppId = useDeviceSpecificAppId ? deviceAppId : appId;
    if (gatewayUrl != null && token != null) {
      final currentPushers = pushers.where((pusher) => pusher.pushkey == token);
      if (currentPushers.length == 1 &&
          currentPushers.first.kind == 'http' &&
          currentPushers.first.appId == thisAppId &&
          currentPushers.first.appDisplayName == clientName &&
          currentPushers.first.deviceDisplayName == client.deviceName &&
          currentPushers.first.lang == _pusherLang &&
          currentPushers.first.data.url.toString() == gatewayUrl &&
          currentPushers.first.data.format ==
              AppConfig.pushNotificationsPusherFormat) {
        Logs().i('[Push] Pusher already set');
      } else {
        Logs().i('Need to set new pusher');
        oldTokens.add(token);
        if (client.isLogged()) {
          setNewPusher = true;
        }
      }
    } else {
      Logs().w('[Push] Missing required push credentials');
    }
    for (final pusher in pushers) {
      if ((token != null &&
              pusher.pushkey != token &&
              deviceAppId == pusher.appId) ||
          oldTokens.contains(pusher.pushkey)) {
        try {
          await client.deletePusher(pusher);
          Logs().i('[Push] Removed legacy pusher for this device');
        } catch (err) {
          Logs().w('[Push] Failed to remove old pusher', err);
        }
      }
    }
    if (setNewPusher) {
      try {
        await client.postPusher(
          Pusher(
            pushkey: token!,
            appId: thisAppId,
            appDisplayName: clientName,
            deviceDisplayName: client.deviceName ?? clientName,
            lang: _pusherLang,
            data: PusherData(
              url: Uri.parse(gatewayUrl!),
              format: AppConfig.pushNotificationsPusherFormat,
              additionalProperties: PlatformInfos.isIOS
                  ? {
                      "default_payload": {
                        "aps": {
                          "mutable-content": 1,
                          "content-available": 1,
                          "badge": 1,
                          "sound": "default",
                          "alert": {
                            "loc-key": "newMessageInTwake",
                            "loc-args": [],
                          },
                        },
                        "pusher_notification_client_identifier":
                            client.pusherNotificationClientIdentifier,
                      },
                    }
                  : {},
            ),
            kind: 'http',
          ),
          append: false,
        );
      } catch (e, s) {
        Logs().e('[Push] Unable to set pushers', e, s);
      }
    }
  }

  bool _wentToRoomOnStartup = false;

  /// Device the push was set up for. A new login (new device) sets it up
  /// again: the previous session's pusher is gone.
  String? _setupPushDeviceId;

  Future<void> setupPush() async {
    Logs().d(
      'SetupPush: loginState=${client.onLoginStateChanged.value} '
      'isMobile=${PlatformInfos.isMobile} '
      'matrixState=${_matrixState != null}',
    );
    if (client.onLoginStateChanged.value != LoginState.loggedIn ||
        !PlatformInfos.isMobile ||
        _matrixState == null) {
      Logs().d('SetupPush: early return - conditions not met');
      return;
    }
    // Guard against double-invocation (factory + ChatList both call setupPush).
    if (_setupPushDeviceId == client.deviceID) {
      Logs().d('SetupPush: already completed, skip');
      return;
    }
    final isRelogin = _setupPushDeviceId != null;
    _setupPushDeviceId = client.deviceID;
    // Do not setup unifiedpush if this has been initialized by
    // an unifiedpush action
    if (upAction) {
      // That action set up the previous device: give the new one a pusher.
      final endpoint = await store.getItem(SettingKeys.unifiedPushEndpoint);
      if (isRelogin && endpoint != null && endpoint.isNotEmpty) {
        await _newUpEndpoint(endpoint, '');
      }
      return;
    }
    if (!PlatformInfos.isIOS &&
        (await UnifiedPush.getDistributors()).isNotEmpty) {
      await setupUp();
    } else {
      await setupPushGateway();
    }

    // Use flutter_local_notifications launch details to handle cold-start
    // ignore: unawaited_futures
    _flutterLocalNotificationsPlugin.getNotificationAppLaunchDetails().then((
      details,
    ) {
      Logs().d(
        '[Push] getNotificationAppLaunchDetails: '
        'details=$details '
        'didLaunch=${details?.didNotificationLaunchApp} '
        'payload=${details?.notificationResponse?.payload}',
      );
      if (details == null ||
          !details.didNotificationLaunchApp ||
          _wentToRoomOnStartup ||
          _matrixState == null) {
        return;
      }
      _wentToRoomOnStartup = true;
      onSelectNotification(details.notificationResponse);
    });
  }

  Future<void> _noFcmWarning() async {
    if (_matrixState == null) {
      return;
    }
    if (await store.getItemBool(SettingKeys.showNoGoogle, true) == true) {
      return;
    }
    await loadLocale();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (PlatformInfos.isAndroid) {
        onFcmError?.call(
          l10n!.noGoogleServicesWarning,
          link: Uri.parse(AppConfig.enablePushTutorial),
        );
        return;
      }
      onFcmError?.call(l10n!.oopsPushError);
    });
  }

  Future<void> setupPushGateway() async {
    Logs().v('Setup Push Gateway');
    if (_pushToken?.isEmpty ?? true) {
      try {
        if (PlatformInfos.isIOS) {
          // Request iOS permission before getting the token
          await fcmSharedIsolate?.requestPermission();
        } else if (Platform.isAndroid) {
          await _flutterLocalNotificationsPlugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission();
        }
        _pushToken = await (Platform.isIOS
            ? apnChannel.invokeMethod("getToken")
            : fcmSharedIsolate?.getToken());
        Logs().d('BackgroundPush::pushToken: $_pushToken');
        if (_pushToken == null) throw ('PushToken is null');
      } catch (e, s) {
        Logs().w('[Push] cannot get token', e, e is String ? null : s);
        await _noFcmWarning();
        return;
      }
    }
    await setupPusher(
      gatewayUrl: AppConfig.pushNotificationsGatewayUrl,
      token: _pushToken,
    );

    if (PlatformInfos.isIOS && _matrixState != null) {
      for (final additionalClient in _matrixState!.accountClients) {
        if (additionalClient == client) continue;
        if (!additionalClient.isLogged()) continue;
        await setupPushForAdditionalClient(additionalClient);
      }
    }
  }

  Future<void> getIosInitialNoti() async {
    try {
      final noti = await apnChannel.invokeMethod('getInitialNoti');
      Logs().v('[Push] Got initial notification: $noti');
      if (noti != null) {
        await iOSUserSelectedNoti(noti);
      }
    } catch (e, s) {
      Logs().e('[Push] Failed to get initial notification', e, s);
    }
  }

  Future<void> iOSUserSelectedNoti(dynamic noti) async {
    // roomId is payload if noti is local
    String? roomId = noti['room_id'];
    var eventId = noti['event_id'] as String?;
    // Set by the NSE from the relation of the event, which stays in clear.
    final pushedThreadRootId = AppConfig.threadsEnabled
        ? noti['thread_root_id'] as String?
        : null;
    String? threadRootId = pushedThreadRootId;
    String? receiverId = noti['receiver_id'] as String?;

    // Remote APN notifications nest the routing data inside 'payload'.
    if (noti['payload'] != null) {
      try {
        final rawPayload = jsonDecode(noti['payload'] as String);
        if (rawPayload is Map<String, dynamic>) {
          final parsed = TwakeLocalNotificationPayload.fromJson(rawPayload);
          if (parsed.roomId != null) roomId = parsed.roomId;
          if (parsed.receiverId != null) receiverId = parsed.receiverId;
          eventId ??= parsed.eventId;
          threadRootId = parsed.threadRootId ?? threadRootId;
        }
      } catch (e) {
        Logs().w('[Push] iOSUserSelectedNoti: failed to parse payload', e);
      }
    }

    final outcome = await _switchAccount(receiverId);
    if (outcome is NotificationAccountFailed) return;
    await goToRoom(
      roomId,
      eventId: eventId,
      threadRootId: threadRootId,
      threadRootKnown: pushedThreadRootId != null,
      switchedClient: outcome is NotificationAccountSwitched
          ? outcome.client
          : null,
    );
  }

  /// Switches the active client to the account matching [receiverId], if it
  /// differs from the current one.
  ///
  /// The outcome carries the newly active [Client] when a switch happened, so
  /// callers can propagate it to navigation and force dependent UI (e.g. the
  /// bottom bar avatar) to refresh, and tells a failed switch from none
  /// needed.
  Future<NotificationAccountOutcome> _switchAccount(String? receiverId) async {
    final host = _matrixState;
    if (host == null) return const NotificationAccountReady();
    return NotificationAccountSwitch(host).switchTo(receiverId);
  }

  /// [client] is set once and does not follow the active account: when its
  /// account logged out and another one stays, a client the app already runs
  /// for that one serves the push.
  Client get _pushClient => ClientManager.serving(
    client,
    _matrixState?.currentClients.whereType<Client>() ?? const [],
  );

  /// The client of the account the push names, or null when that account is
  /// not signed in here; a push naming no account goes to [_pushClient].
  Client? _receivingClient(dynamic message) => ClientManager.receivingFromPush(
    _matrixState?.currentClients.whereType<Client>() ?? const [],
    message,
    fallback: _pushClient,
  );

  void onReceiveNotification(dynamic message) {
    Logs().d('BackgroundPush::onReceiveNotification(): Message $message}');
    final notification = _parseMessagePayload(message);
    final receiving = _receivingClient(message);
    if (receiving == null) {
      Logs().w('[Push] Push for an account not signed in here: not shown');
      return;
    }
    _clearReadRooms(notification, receiving);
    pushHelper(
      notification,
      client: receiving,
      l10n: l10n,
      activeRoomId: _matrixState?.activeRoomId,
      activeThread: _matrixState?.activeThread,
      onSelectNotification: (data) =>
          onSelectNotification(data, eventId: notification.eventId),
    );
    Logs().d('BackgroundPush::onMessage(): finished pushHelper');
  }

  Future<void> onSelectNotification(
    NotificationResponse? response, {
    String? eventId,
  }) async {
    TwakeLocalNotificationPayload payload;
    try {
      final text = response?.payload;
      final raw =
          jsonDecode(text == null || text.isEmpty ? '{}' : text)
              as Map<String, dynamic>;
      payload = TwakeLocalNotificationPayload.fromJson(raw);
    } catch (e) {
      Logs().w('[Push] onSelectNotification: failed to parse payload', e);
      payload = TwakeLocalNotificationPayload.empty();
    }
    Logs().d(
      'BackgroundPush::onSelectNotification() roomId - ${payload.roomId} ||eventId - $eventId',
    );
    final outcome = await _switchAccount(payload.receiverId);
    if (outcome is NotificationAccountFailed) return;
    final call = CallRingNotification.ringOf(response?.payload)?.ring;
    if (call != null && call.expiresAt.isAfter(DateTime.now())) {
      final isAnswered =
          response?.actionId == CallRingNotification.answerAction;
      // A closed app gets the full-screen intent twice: as it opens, then
      // from its launch details.
      if (_openedRingId == call.eventId) {
        if (isAnswered) _answerShownRing(call.eventId);
        return;
      }
      _openedRingId = call.eventId;
      final navigator = await _navigatorOnceBuilt();
      if (navigator == null) {
        _openedRingId = null;
      } else {
        await IncomingCallScreen.open(navigator, call, isAnswered: isAnswered);
        return;
      }
    }
    await goToRoom(
      payload.roomId,
      eventId: eventId ?? payload.eventId,
      threadRootId: payload.threadRootId,
      // Our payload says whether it is a thread reply: no event fetch.
      threadRootKnown: payload.eventId != null,
      switchedClient: outcome is NotificationAccountSwitched
          ? outcome.client
          : null,
    );
  }

  String? _openedRingId;

  /// Its full-screen screen shows it: the screen answers.
  void _answerShownRing(String ringId) {
    final context = TwakeApp.callNavigatorKey.currentContext;
    if (context == null) return;
    ProviderScope.containerOf(
      context,
      listen: false,
    ).read(ringAnswerControllerProvider.notifier).answer(ringId);
  }

  /// A closed app opened by a call gets its response before its first screen.
  static Future<NavigatorState?> _navigatorOnceBuilt() async {
    try {
      return await TwakeApp.callNavigatorBuilt.built.timeout(
        const Duration(seconds: 10),
      );
    } on TimeoutException {
      return null;
    }
  }

  Future<void> goToRoom(
    String? roomId, {
    String? eventId,
    String? threadRootId,
    bool threadRootKnown = false,
    Client? switchedClient,
  }) async {
    try {
      Logs().v('[Push] Attempting to go to room $roomId...');
      await _clearAllNavigatorAvailable(roomId: roomId);
      if (_matrixState == null || roomId == null) {
        return;
      }
      final activeClient =
          switchedClient ?? _matrixState!.clientOrNull ?? client;
      await activeClient.roomsLoading;
      await activeClient.accountDataLoading;
      // ignore: unused_local_variable
      final isStory =
          activeClient
              .getRoomById(roomId)
              ?.getState(EventTypes.RoomCreate)
              ?.content
              .tryGet<String>('type') ==
          ClientStoriesExtension.storiesRoomType;
      if (activeClient.getRoomById(roomId) == null) {
        Logs().v('[Push] Room $roomId not found, syncing...');
        await activeClient.waitForRoomInSync(roomId);
      }
      await _handleRedirectRoom(
        activeClient,
        roomId,
        eventId: eventId,
        threadRootId: threadRootId,
        threadRootKnown: threadRootKnown,
        switchedClient: switchedClient,
      );
    } catch (e, s) {
      Logs().e('[Push] Failed to open room', e, s);
    }
  }

  Future<void> setupUp() async {
    await UnifiedPush.register();
  }

  Future<void> _newUpEndpoint(String newEndpoint, String i) async {
    upAction = true;
    if (newEndpoint.isEmpty) {
      await _upUnregistered(i);
      return;
    }
    var endpoint =
        'https://matrix.gateway.unifiedpush.org/_matrix/push/v1/notify';
    try {
      final url = Uri.parse(newEndpoint)
          .replace(path: '/_matrix/push/v1/notify', query: '')
          .toString()
          .split('?')
          .first;
      final res = json.decode(
        utf8.decode((await http.get(Uri.parse(url))).bodyBytes),
      );
      if (res['gateway'] == 'matrix' ||
          (res['unifiedpush'] is Map &&
              res['unifiedpush']['gateway'] == 'matrix')) {
        endpoint = url;
      }
    } catch (e) {
      Logs().i(
        '[Push] No self-hosted unified push gateway present: $newEndpoint',
      );
    }
    Logs().i('[Push] UnifiedPush using endpoint $endpoint');
    final oldTokens = <String?>{};
    try {
      final fcmToken = await fcmSharedIsolate?.getToken();
      oldTokens.add(fcmToken);
    } catch (_) {}
    await setupPusher(
      gatewayUrl: endpoint,
      token: newEndpoint,
      oldTokens: oldTokens,
      useDeviceSpecificAppId: true,
    );
    useUpEndpoint(newEndpoint);
    await store.setItem(SettingKeys.unifiedPushEndpoint, newEndpoint);
    await store.setItemBool(SettingKeys.unifiedPushRegistered, true);
  }

  Future<void> _upUnregistered(String i) async {
    upAction = true;
    Logs().i('[Push] Removing UnifiedPush endpoint...');
    useUpEndpoint(null);
    final oldEndpoint = await store.getItem(SettingKeys.unifiedPushEndpoint);
    await store.setItemBool(SettingKeys.unifiedPushRegistered, false);
    await store.deleteItem(SettingKeys.unifiedPushEndpoint);
    if (oldEndpoint?.isNotEmpty ?? false) {
      // remove the old pusher
      await setupPusher(oldTokens: {oldEndpoint});
    }
  }

  Future<void> _onUpMessage(Uint8List message, String i) async {
    upAction = true;
    final data = Map<String, dynamic>.from(
      json.decode(utf8.decode(message))['notification'],
    );
    // UP may strip the devices list
    data['devices'] ??= [];
    final notification = PushNotification.fromJson(data);
    _clearReadRooms(notification, _pushClient);
    await pushHelper(
      notification,
      client: _pushClient,
      l10n: l10n,
      activeRoomId: _matrixState?.activeRoomId,
      activeThread: _matrixState?.activeThread,
      onSelectNotification: (data) =>
          onSelectNotification(data, eventId: notification.eventId),
    );
  }

  /// Workaround for the problem that local notification IDs must be int but we
  /// sort by [roomId] which is a String. To make sure that we don't have duplicated
  /// IDs we map the [roomId] to a number and store this number.
  late Map<String, int> idMap;

  Future<void> _loadIdMap() async {
    idMap = Map<String, int>.from(
      json.decode(
        (await store.getItem(SettingKeys.notificationCurrentIds)) ?? '{}',
      ),
    );
  }

  bool _clearingPushLock = false;

  // Sent when unread counts change, e.g. a room read on another device: the
  // push names no room, a sync tells which ones were read.
  void _clearReadRooms(PushNotification notification, Client receiving) {
    if (notification.eventId == null &&
        notification.counts != null &&
        !_syncLoopClears(receiving)) {
      unawaited(_onClearingPush(receiving: receiving));
    }
  }

  /// In foreground the sync loop of the active account runs, and the room sync
  /// listener clears what it syncs.
  bool _syncLoopClears(Client receiving) =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      identical(receiving, _roomSyncClient) &&
      identical(receiving, _matrixState?.clientOrNull);

  /// Rooms refreshed by a sync and not checked yet: only their unread
  /// counts are fresh enough to clear their notification.
  final Set<String> _syncedRoomIds = {};

  /// Accounts whose clearing push arrived during a sweep: their counts need
  /// another sync.
  final Set<Client> _pendingServerSweeps = {};

  /// oneShotSync() completes normally on a failed sync: only its status tells.
  Future<bool> _syncSucceeded(Client pushClient) async {
    try {
      Logs().v('[Push] single oneShotSync');
      await pushClient.oneShotSync();
    } catch (e) {
      Logs().v('[Push] Error one-shot syncing', e);
      return false;
    }
    return pushClient.onSyncStatus.value?.status != SyncStatus.error;
  }

  /// Syncs [receiving] when a clearing push names it, else checks the rooms
  /// the push client synced.
  Future<void> _onClearingPush({Client? receiving}) async {
    if (_clearingPushLock) {
      if (receiving != null) _pendingServerSweeps.add(receiving);
      return;
    }
    final getFromServer = receiving != null;
    final pushClient = receiving ?? _pushClient;
    if (!pushClient.isLogged()) return;
    try {
      _clearingPushLock = true;
      // The rooms are read from the database after the first frame. Unread,
      // they leave no room to clear: the notifications stay.
      await pushClient.roomsLoading?.then(
        (_) {},
        onError: (e) => Logs().w('[Push] Rooms not loaded', e),
      );
      late Iterable<String> emptyRooms;
      if (getFromServer) {
        Logs().v('[Push] Got new clearing push');
        if (pushClient.syncPending) {
          Logs().v('[Push] waiting for existing sync');
          await pushClient.oneShotSync().catchError((_) {});
        }
        // Without a fresh sync, the counts are stale: keep the notifications.
        emptyRooms = await _syncSucceeded(pushClient)
            ? pushClient.rooms
                  .where((r) => r.hasNoPendingNotification)
                  .map((r) => r.id)
            : const [];
      } else {
        final syncedRoomIds = {..._syncedRoomIds};
        _syncedRoomIds.clear();
        emptyRooms = pushClient.rooms
            .where((r) => syncedRoomIds.contains(r.id))
            .where((r) => r.hasNoPendingNotification)
            .map((r) => r.id);
      }
      await _loadIdMap();
      final clearedRoomIds = <String>{};
      for (final roomId in emptyRooms) {
        final id = idMap[roomId];
        if (id != null) {
          clearedRoomIds.add(roomId);
          await _flutterLocalNotificationsPlugin.cancel(id);
        }
      }
      if (clearedRoomIds.isNotEmpty) {
        // Reload: a notification may have mapped a new room while cancelling.
        await _loadIdMap();
        idMap.removeWhere((roomId, _) => clearedRoomIds.contains(roomId));
        await store.setItem(
          SettingKeys.notificationCurrentIds,
          json.encode(idMap),
        );
      }
    } finally {
      _clearingPushLock = false;
    }
    while (_pendingServerSweeps.isNotEmpty) {
      final next = _pendingServerSweeps.first;
      _pendingServerSweeps.remove(next);
      if (next.isLogged()) return _onClearingPush(receiving: next);
    }
    // Rooms synced while this sweep ran.
    if (_syncedRoomIds.isNotEmpty) await _onClearingPush();
  }

  PushNotification _parseMessagePayload(dynamic message) {
    Logs().d('BackgroundPush::_parseMessagePayload()');
    try {
      return PushNotificationExtensions().fromOriginalJson(
        Map<String, dynamic>.from(message['data'] ?? message),
      );
    } catch (e) {
      Logs().e('BackgroundPush::_parseMessagePayload() exception: $e');
      return PushNotificationExtensions().error();
    }
  }

  void clearAllNotifications() {
    if (Platform.isIOS) {
      apnChannel.invokeMethod('clearAll');
    }
  }

  Future<void> removeCurrentPusher() async {
    if (_pushToken == null) return;
    await setupPusher(oldTokens: {_pushToken});
  }

  Future<void> _handleInnerNavigation() async {
    if (TwakeApp.isCurrentPageIsNotRooms()) {
      return;
    }

    if (TwakeApp.isCurrentPageIsInRooms()) {
      Logs().d("BackgroundPush::_handleInnerNavigation():  CurrentRoomActive");
      TwakeApp.router.go(
        '/rooms',
        extra: ReceiveContentArgs(
          newActiveClient: client,
          activeDestination: AdaptiveDestinationEnum.rooms,
        ),
      );
      await Future.delayed(const Duration(milliseconds: 500));
    }
  }

  Future<void> _clearAllNavigatorAvailable({String? roomId}) async {
    Logs().d(
      "BackgroundPush:: - Current active room id ${TwakeApp.router.activeRoomId}",
    );
    if (isCurrentRoomActive(roomId)) {
      return;
    }

    await _handleInnerNavigation();
  }

  Future<void> _handleRedirectRoom(
    Client client,
    String roomId, {
    String? eventId,
    String? threadRootId,
    bool threadRootKnown = false,
    Client? switchedClient,
  }) async {
    final extra = switchedClient != null
        ? SwitchActiveAccountBodyArgs(newActiveClient: switchedClient)
        : null;
    final location = threadRootId != null || threadRootKnown
        ? notificationLocation(
            roomId: roomId,
            eventId: eventId,
            threadRootId: threadRootId,
          )
        : await resolveNotificationLocation(client, roomId, eventId: eventId);
    TwakeApp.router.go(location, extra: extra);
  }
}
