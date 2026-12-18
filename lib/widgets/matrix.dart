import 'package:twake_chat/data/presence/datasources_impl/matrix_own_presence_source.provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/do_not_disturb_publisher.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/utils/desktop_lifecycle.dart';
import 'package:twake_chat/utils/dock_badge.dart';
import 'package:twake_chat/utils/secure_storage.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:twake_chat/presentation/extensions/go_router_extensions.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/data/local/localizations/language_cache_manager.provider.dart';
import 'package:twake_chat/data/repository/user_info_repository.provider.dart';
import 'package:twake_chat/data/model/federation_server/federation_configuration.dart';
import 'package:twake_chat/data/model/federation_server/federation_server_information.dart';
import 'package:twake_chat/domain/cached_files/usecases/delete_expired_cached_files_use_case.provider.dart';
import 'package:twake_chat/domain/app_state/room/create_support_chat_state.dart';
import 'package:twake_chat/domain/exception/federation_configuration_not_found.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/domain/usecase/room/create_support_chat_interactor.dart';
import 'package:twake_chat/domain/matrix_events/event_type_rules.dart';
import 'package:twake_chat/event/twake_event_types.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/presentation/mixins/connectivity_mixin.dart';
import 'package:twake_chat/presentation/mixins/init_config_mixin.dart';
import 'package:twake_chat/presentation/model/client_login_state_event.dart';
import 'package:twake_chat/widgets/layouts/agruments/logout_body_args.dart';
import 'package:just_audio/just_audio.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'package:adaptive_dialog/adaptive_dialog.dart';
import 'package:collection/collection.dart';
import 'package:desktop_notifications/desktop_notifications.dart';
import 'package:twake_chat/data/hive/hive_collection_tom_database.dart';
import 'package:twake_chat/data/network/interceptor/authorization_interceptor.provider.dart';
import 'package:twake_chat/data/network/interceptor/dynamic_url_interceptor.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/di/global/network_di.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/domain/model/tom_configurations.dart';
import 'package:twake_chat/domain/model/tom_server_information.dart';
import 'package:twake_chat/pages/chat_list/receive_sharing_intent_mixin.dart';
import 'package:twake_chat/domain/account/entities/account.dart';
import 'package:twake_chat/domain/account/entities/account_id.dart';
import 'package:twake_chat/domain/account/entities/accounts_state.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/pages/contacts_tab/providers/contacts_providers.dart';
import 'package:twake_chat/domain/account/usecases/create_account_candidate_usecase.provider.dart';
import 'package:twake_chat/domain/account/usecases/prune_pending_push_removals_usecase.provider.dart';
import 'package:twake_chat/domain/account/usecases/retryable_push_removals_usecase.provider.dart';
import 'package:twake_chat/data/account/datasources_impl/client_manager_account_data_source.provider.dart';
import 'package:twake_chat/data/account/repositories/account_repository_impl.provider.dart';
import 'package:twake_chat/data/account/sources/account_client_registry.provider.dart';
import 'package:twake_chat/providers/analytics/analytics_providers.dart';
import 'package:twake_chat/providers/account_switch_coordinator.dart';
import 'package:twake_chat/providers/account_switch_effects_provider.dart';
import 'package:twake_chat/providers/accounts_provider.dart';
import 'package:twake_chat/data/repository/federation_configurations_repository_impl.provider.dart';
import 'package:twake_chat/data/repository/tom_configurations_repository_impl.provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/account_services_providers.dart';
import 'package:twake_chat/data/account/client_subscriptions.dart';
import 'package:twake_chat/domain/room_notifications/expired_mutes_lifter.dart';
import 'package:twake_chat/domain/room_notifications/usecases/lift_expired_mutes_usecase.provider.dart';
import 'package:twake_chat/providers/login_candidate_provider.dart';
import 'package:twake_chat/providers/login_configuration_persister_provider.dart';
import 'package:twake_chat/data/account/login_host.dart';
import 'package:twake_chat/data/account/login_sessions.dart';
import 'package:twake_chat/providers/login_sessions_provider.dart';
import 'package:twake_chat/data/account/login_state_watcher.dart';
import 'package:twake_chat/data/account/logout_removal_plan.dart';
import 'package:twake_chat/data/account/push_teardown.dart';
import 'package:twake_chat/providers/push_removals_controller.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';
import 'package:twake_chat/data/account/rollback_removals.dart';
import 'package:twake_chat/providers/rollback_removals_provider.dart';
import 'package:twake_chat/providers/twake_supported_provider.dart';
import 'package:twake_chat/data/account/logout_removals.dart';
import 'package:twake_chat/data/account/quiet_logouts.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/pages/chat/providers/chat_providers.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_homeserver_summary_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_pending_sends_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_stored_homeserver_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/client_well_known_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/download_file_extension.dart';
import 'package:twake_chat/utils/notification_account_switch.dart';
import 'package:twake_chat/utils/offline_failure.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/share_targets.dart';
import 'package:twake_chat/utils/share_targets_channel.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/twake_components/twake_toast/twake_toast.dart';
import 'package:twake_chat/utils/uia_request_manager.dart';
import 'package:twake_chat/utils/url_launcher.dart';
import 'package:twake_chat/widgets/set_active_client_state.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_app_lock/flutter_app_lock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show
        ConsumerState,
        ConsumerStatefulWidget,
        ProviderContainer,
        ProviderScope;
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/providers/emoji_data_provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../config/chat_display_settings.dart';
import '../config/setting_keys.dart';
import '../pages/key_verification/key_verification_dialog.dart';
import '../utils/background_push.dart';
import '../utils/famedlysdk_store.dart';
import 'local_notifications_extension.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:twake_chat/data/model/push/twake_local_notification_payload.dart';
import 'package:twake_chat/utils/flutter_local_notifications_port.dart';

class Matrix extends ConsumerStatefulWidget {
  final Widget? child;

  final Map<String, String>? queryParameters;

  const Matrix({this.child, this.queryParameters, super.key});

  @override
  MatrixState createState() => MatrixState();

  /// Returns the (nearest) Client instance of your application.
  static MatrixState of(BuildContext context) =>
      Provider.of<MatrixState>(context, listen: false);

  static MatrixState read(BuildContext context) => context.read<MatrixState>();
}

class MatrixState extends ConsumerState<Matrix>
    with
        WidgetsBindingObserver,
        ReceiveSharingIntentMixin,
        InitConfigMixin,
        ConnectivityMixin
    implements AccountSwitchEffects, NotificationAccountHost {
  AudioPlayer audioPlayer = AudioPlayer();
  final ValueNotifier<Event?> voiceMessageEvent = ValueNotifier(null);

  final ValueNotifier<AudioPlayerStatus> currentAudioStatus = ValueNotifier(
    AudioPlayerStatus.notDownloaded,
  );

  StreamSubscription<PlayerState>? _audioPlayerStateSubscription;

  late final AccountSwitchCoordinator _switchCoordinator;
  late final AccountSwitchEffectsHolder _switchEffects;
  Store store = Store();
  // TODO: [transitional] migrate call sites to loginHomeserverSummaryProvider and remove this getter/setter.
  HomeserverSummary? get loginHomeserverSummary =>
      ref.read(loginHomeserverSummaryProvider);

  set loginHomeserverSummary(HomeserverSummary? summary) =>
      ref.read(loginHomeserverSummaryProvider.notifier).set(summary);
  XFile? loginAvatar;

  bool waitForFirstSync = false;

  ValueNotifier<bool> showQrCodeDownload = ValueNotifier(false);

  ValueNotifier<bool> showToMBootstrap = ValueNotifier(false);

  bool get twakeSupported => ref.read(twakeSupportedProvider);

  BackgroundPush? backgroundPush;

  bool get isValidActiveClient => ref.read(activeMatrixClientProvider) != null;

  /// Every account the app lists (the former `widget.clients`).
  @override
  List<Client> get accountClients => ref.read(accountClientsProvider);

  /// The client whose HTTP client is closed with this state. `ref` is unsafe
  /// in `dispose`, so it is kept here as the accounts change.
  Client? _httpClientOwner;

  Client? _currentHttpClientOwner() =>
      ref.read(activeMatrixClientProvider) ??
      ref.read(accountClientsProvider).firstOrNull;

  Client get _workingClient => _switchCoordinator.target ?? client;

  Client get client =>
      ref.read(activeMatrixClientProvider) ?? accountClients.first;

  /// Null-safe accessor for the active client.
  ///
  /// Returns the same client as [client] whenever any account exists, but
  /// returns null instead of throwing [StateError] on an empty account list
  /// (a logged-out boot with `clients: []`).
  Client? get clientOrNull => accountClients.isEmpty ? null : client;

  /// True only when an account exists AND it is logged in.
  /// Safe to call during a logged-out boot (returns false on empty clients).
  bool isLoggedInClient() => clientOrNull?.isLogged() ?? false;

  // TODO: 28Dec2023 Disable until support voip
  bool get webrtcIsSupported => false;

  // VoipPlugin? voipPlugin;

  bool get isMultiAccount => accountClients.length > 1;

  int getClientIndexByMatrixId(String matrixId) =>
      accountClients.indexWhere((client) => client.userID == matrixId);

  String? supportChatRoomId;

  /// True when [target] is the active account and no switch away from it is
  /// running. During a switch the active account is still the one being left,
  /// and asking for it cancels the switch, so it is not "already active".
  @override
  bool isSettledOn(Client target) =>
      ref.read(accountsProvider) is! Switching && target == client;

  @override
  Future<SetActiveClientState> setActiveClient(Client? newClient) async {
    final id = newClient?.clientName;
    if (newClient == null || !accountClients.any((c) => c.clientName == id)) {
      Logs().w(
        'Tried to set an unknown client ${newClient?.clientName} as active',
      );
      return SetActiveClientState.unknownClient;
    }
    // The lookup in progress belongs to the account being left.
    final before = ref.read(accountsProvider);
    if (before is Active && before.activeId != id) {
      unawaited(cancelContactsLookup());
    }
    // Always through the notifier, which orders the calls: asking for the
    // account that is active now still cancels a switch away from it that is
    // queued but not started, so the last request wins.
    try {
      await ref.read(accountsProvider.notifier).switchTo(AccountId(id!));
    } on UnknownAccountException {
      return SetActiveClientState.unknownClient;
    } on InvalidAccountTransitionException catch (e) {
      Logs().w(
        'Cannot switch to client ${newClient.clientName}: '
        '${e.transition} is not allowed from ${e.stateName}',
      );
      return SetActiveClientState.unavailable;
    } on SwitchSupersededException {
      // A newer request won: this one did not make the account active, but
      // the account itself is fine.
      return SetActiveClientState.superseded;
    }
    final accounts = ref.read(accountsProvider);
    if (accounts is Active && accounts.activeId == id) {
      await _switchCoordinator.activateCurrent();
    }
    return SetActiveClientState.success;
  }

  // The switch side effects: the coordinator decides when and in which order,
  // these are the bodies that need this state's context and interceptors.
  @override
  Future<void> loadCachedHomeserverInfo(Client client, SwitchToken token) =>
      _loadCachedHomeserverInformation(client, token);

  @override
  Future<void> setUpToM(Client client, SwitchToken token) =>
      _setUpToMServicesWhenChangingActiveClient(client, token);

  @override
  Future<void> persistActiveAccount(Client client, SwitchToken token) =>
      _storePersistActiveAccount(client, token);

  @override
  Future<void> loadUserInfo(Client client, SwitchToken token) =>
      _getUserInfoWithActiveClient(client, token);

  @override
  Future<void> loadHomeserverInfo(Client client, SwitchToken token) =>
      _getHomeserverInformation(client, token);

  @override
  void refreshContacts(Client client) {
    _rememberContactOwner(client);
    final userId = client.userID;
    if (userId != null) {
      unawaited(ref.read(contactSyncServiceProvider(userId)).refresh());
    }
  }

  @override
  void configureSentryUser(Client client) => Sentry.configureScope(
    (scope) =>
        scope.setUser(SentryUser(username: client.userID, name: client.userID)),
  );

  /// The support chat lookup of the active account. Kept to be cancelled by
  /// the next run: a sync of an account left behind must not write its room
  /// with the discovery of the account now active.
  StreamSubscription? _supportChatSyncSubscription;
  StreamSubscription? _supportChatSubscription;

  void _cancelSupportChat() {
    _supportChatSyncSubscription?.cancel();
    _supportChatSyncSubscription = null;
    _supportChatSubscription?.cancel();
    _supportChatSubscription = null;
  }

  @override
  void createSupportChat(Client client) {
    _cancelSupportChat();
    Object createSupportChatState = CreateSupportChatInitial();
    supportChatRoomId = null;
    // Read now: another account's switch may replace the summary before the first sync.
    final discovery = loginHomeserverSummary?.discoveryInformation;
    _supportChatSyncSubscription = client.onSync.stream.listen((_) {
      if (createSupportChatState is! CreateSupportChatInitial) return;
      createSupportChatState = CreatingSupportChat();
      _supportChatSubscription = getIt
          .get<CreateSupportChatInteractor>()
          .execute(client, cachedDiscovery: discovery)
          .listen((state) {
            createSupportChatState = state.fold(
              (failure) => failure,
              (success) => success,
            );
            supportChatRoomId = state.fold(
              (failure) => null,
              (success) => switch (success) {
                SupportChatExisted(:final roomId) => roomId,
                SupportChatCreated(:final roomId) => roomId,
                _ => null,
              },
            );
          }, onDone: _cancelSupportChat);
    });
  }

  /// A fresh copy on every call: callers filter it in place.
  List<Client?> get currentClients => List<Client?>.from(accountClients);

  /// The unlogged client a login screen uses: the placeholder of a logged-out
  /// boot, else the pending candidate, else a new one. Its lifecycle belongs
  /// to `LoginSessions`.
  Future<Client> getLoginClient() => _loginSessions.loginClient();

  Client? getClientByUserId(String userId) =>
      accountClients.firstWhereOrNull((c) => c.userID == userId);

  Client? getClientByName(String name) =>
      accountClients.firstWhereOrNull((c) => c.clientName == name);

  Map<String, dynamic>? shareContent;

  List<Map<String, dynamic>?> get shareContentList => _shareContentList ?? [];

  set shareContentList(List<Map<String, dynamic>?>? content) {
    _shareContentList = content;
  }

  void clearShareContentList() {
    _shareContentList = null;
  }

  List<Map<String, dynamic>?>? _shareContentList;

  File? wallpaper;

  void _initWithStore() async {
    final client = clientOrNull;
    if (client == null) return;
    try {
      if (client.isLogged()) {
        // TODO: Figure out how this works in multi account
        final statusMsg = await store.getItem(SettingKeys.ownStatusMessage);
        if (statusMsg != null && statusMsg.isNotEmpty && mounted) {
          Logs().v('Send cached status message: "$statusMsg"');
          final statusSource = ref.listenManual(
            statusMessagePublishSourceProvider(client),
            (_, _) {},
          );
          try {
            await statusSource.read().publishStatusMessage(statusMsg);
          } finally {
            statusSource.close();
          }
        }
      }
    } catch (e, s) {
      // The login state stream has a handler for errors (`LoginStateWatcher`);
      // the failure goes to Sentry here instead of escaping as an uncaught
      // async error from this `async` void method.
      client.onLoginStateChanged.addError(e, s);
      await Sentry.captureException(e, stackTrace: s);
    }
  }

  /// Owned by the keep-alive providers in `account_services_providers.dart`.
  /// Those providers free them; this state only cancels its subscriptions.
  late final ClientSubscriptions _subscriptions;
  late final QuietLogouts _quietLogouts;
  late final LogoutRemovals _logoutRemovals;
  late final LogoutRemovals _candidateRemovals;
  late final LogoutRemovals _pushRemovals;
  late final PushRemovalsController _pushController;
  late final PushTeardown _pushTeardown = _MatrixPushTeardown(this);

  /// What a rolled-back login leaves behind: held as unavailable, recorded
  /// across restarts and retried in the background.
  late final RollbackRemovals _rollbackRemovals;

  /// Read in `initState`, so a failure can still be reported once the widget
  /// is unmounted (a login session can outlive it).
  late final ReportFailure _reportFailure;
  final _lastSyncErrorSentAt = <String, DateTime>{};

  static const _syncErrorSentryThrottle = Duration(minutes: 10);

  final StreamController<ClientLoginStateEvent> onClientLoginStateChanged =
      StreamController.broadcast();
  final initSettingsCompleter = Completer<void>();
  bool _hasSetupSharingStreams = false;

  String? _cachedPassword;
  Timer? _cachedPasswordClearTimer;

  String? get cachedPassword => _cachedPassword;

  set cachedPassword(String? p) {
    Logs().d('Password cached');
    _cachedPasswordClearTimer?.cancel();
    _cachedPassword = p;
    _cachedPasswordClearTimer = Timer(const Duration(minutes: 10), () {
      _cachedPassword = null;
      Logs().d('Cached Password cleared');
    });
  }

  String? get activeRoomId => TwakeApp.router.activeRoomId;

  ({String roomId, String threadRootId})? get activeThread =>
      TwakeApp.router.activeThread;

  final linuxNotifications = PlatformInfos.isLinux
      ? NotificationsClient()
      : null;
  final Map<String, int> linuxNotificationIds = {};
  final macosNotifications = PlatformInfos.isMacOS
      ? FlutterLocalNotificationsPort()
      : null;

  final _desktopLifecycle = DesktopLifecycle(
    MethodChannelDesktopLifecyclePort(),
    isMacOS: PlatformInfos.isMacOS,
  );
  final _dockBadge = DockBadgeUpdater(FlutterAppBadgerDockPort());

  /// macOS: keep the app alive in the Dock while an account is signed in, and
  /// show the unread total of all accounts on the Dock icon.
  void _updateMacosDock({Client? loggedOut}) {
    if (!PlatformInfos.isMacOS) return;
    final clients = accountClients.where((c) => c != loggedOut).toList();
    unawaited(
      _desktopLifecycle.onLoginStateChanged(
        isLoggedIn: clients.any((c) => c.isLogged()),
      ),
    );
    unawaited(
      _dockBadge.update([
        for (final c in clients)
          // A left or banned room keeps its counts (includeLeave sync).
          for (final r in c.rooms.where(
            (r) =>
                r.membership == Membership.join ||
                r.membership == Membership.invite,
          ))
            // switch to unreadBadgeCount once threads land
            DockBadgeRoom(
              notificationCount: r.notificationCount,
              highlightCount: r.highlightCount,
              isInvite: r.membership == Membership.invite,
              isMuted: r.isMuted,
            ),
      ]),
    );
  }

  /// Rooms with a macOS notification on screen, with the account it is for.
  final Map<String, String> macosNotifiedRooms = {};

  static String? _payloadEventId(NotificationResponse? r) {
    try {
      return TwakeLocalNotificationPayload.fromJson(
        jsonDecode(r?.payload ?? '{}') as Map<String, dynamic>,
      ).eventId;
    } catch (_) {
      return null;
    }
  }

  late final _loginHost = _MatrixLoginHost(this);
  late final LoginSessions _loginSessions;

  /// The host the login sessions use. Tests call the adapter through it.
  @visibleForTesting
  LoginHost get loginHost => _loginHost;

  @override
  void initState() {
    super.initState();
    // The boot clients and the persisted state are overridden by `main` when
    // the container is made; the account state adopts them on its first read.
    _subscriptions = ref.read(clientSubscriptionsProvider);
    // The macOS permission is asked after the first sync, not here. A tap
    // reuses the mobile push routing (account switch, then the room).
    unawaited(
      macosNotifications
          ?.init(
            (r) => (backgroundPush ??= BackgroundPush(
              this,
              client,
            )).onSelectNotification(r, eventId: _payloadEventId(r)),
          )
          .catchError(
            (Object e, StackTrace s) => _report(e, s, 'notification init'),
          ),
    );
    _quietLogouts = ref.read(quietLogoutsProvider);
    _logoutRemovals = ref.read(logoutRemovalsProvider);
    _candidateRemovals = ref.read(candidateRemovalsProvider);
    _pushRemovals = ref.read(pushRemovalsProvider);
    _rollbackRemovals = ref.read(rollbackRemovalsProvider);
    _reportFailure = ref.read(reportFailureProvider);
    // The coordinator registers the switch handler when it is read. It reads
    // the effects only when a switch runs, so they are set right after the
    // first build: a provider cannot be written while the tree is building.
    _switchEffects = ref.read(accountSwitchEffectsHolderProvider.notifier);
    _pushController = ref.read(pushRemovalsControllerProvider.notifier);
    _switchCoordinator = ref.read(accountSwitchCoordinatorProvider);
    // TODO: [transitional] TW-3302: the login host, the switch effects and the
    // push teardown are pushed from this widget into providers because the
    // side effects of an account still need its state and context. They are
    // cleared in `dispose`, and go when those effects move out of the widget.
    _loginSessions = ref.read(loginSessionsProvider)..attach(_loginHost);
    _httpClientOwner = _currentHttpClientOwner();
    ref.listenManual(
      accountsProvider,
      (_, _) => _httpClientOwner = _currentHttpClientOwner(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted) {
        _switchEffects.set(this);
        _pushController.setTeardown(_pushTeardown);
      }
      WidgetsBinding.instance.addObserver(this);
      await initMatrix();
      await ref.read(emojiDataProvider.future);
      await tryToGetFederationConfigurations();
      initConfigMobile().then((_) => initSettings());
    });
  }

  /// Sets up sharing intent stream listeners and caches initial values
  /// This should be called as soon as the app opens
  /// Both file and URI streams are set up immediately and cache all incoming values
  /// Cached values are processed after _trySync completes
  ///
  /// IMPORTANT: This method must be awaited to ensure initial intents are
  /// cached before processCachedSharingIntents() is called.
  Future<void> _setupSharingStreamsOnce() async {
    if (_hasSetupSharingStreams) return;
    Logs().d(
      'MatrixState::_setupSharingStreamsOnce: Setting up sharing intent streams',
    );
    try {
      await setupSharingIntentStreams();
      _hasSetupSharingStreams = true;
    } catch (e, s) {
      Logs().wtf(
        'MatrixState::_setupSharingStreamsOnce: Failed to setup sharing streams',
        e,
        s,
      );
      // Optionally rethrow if this is critical
    }
  }

  Future<void> _registerSubs(String name) async {
    final currentClient = getClientByName(name);
    if (currentClient == null) {
      Logs().w(
        'Attempted to register subscriptions for non-existing client $name',
      );
      return;
    }
    // No await before the listens: onLoginStateChanged does not replay.
    _subscriptions.open(name);
    _subscriptions.keep(
      name,
      'roomKeyRequest',
      () => currentClient.onRoomKeyRequest.stream.listen((
        RoomKeyRequest request,
      ) async {
        if (accountClients.any(
          ((cl) =>
              cl.userID == request.requestingDevice.userId &&
              cl.identityKey == request.requestingDevice.curve25519Key),
        )) {
          Logs().i(
            '[Key Request] Request is from one of our own clients, forwarding the key...',
          );
          await request.forwardKey();
        }
      }).cancel,
    );
    _subscriptions.keep(
      name,
      'keyVerificationRequest',
      () => currentClient.onKeyVerificationRequest.stream.listen((
        KeyVerification request,
      ) async {
        var hidPopup = false;
        request.onUpdate = () {
          if (!hidPopup &&
              {
                KeyVerificationState.done,
                KeyVerificationState.error,
              }.contains(request.state)) {
            Navigator.of(context).pop('dialog');
          }
          hidPopup = true;
        };
        request.onUpdate = null;
        hidPopup = true;
        await KeyVerificationDialog(request: request).show(
          TwakeApp.router.routerDelegate.navigatorKey.currentContext ?? context,
        );
      }).cancel,
    );
    _subscriptions.keep(
      name,
      'loginState',
      () => const LoginStateWatcher()
          .track(
            currentClient.onLoginStateChanged.stream,
            (state) => _listenLoginStateChanged(state, currentClient),
          )
          .cancel,
    );
    _subscriptions.keep(
      name,
      'sessionCleared',
      () => currentClient.onSessionCleared.stream.listen((reason) {
        if (_endedOnServer.contains(reason)) {
          _sessionsEndedOnServer.add(name);
        } else {
          _sessionsEndedOnServer.remove(name);
        }
      }).cancel,
    );
    if (PlatformInfos.isIOS) {
      _subscriptions.keep(
        name,
        'leftShareTargets',
        () => currentClient.onSync.stream
            .listen(
              (update) => ShareTargetsChannel.remove(
                leftShareTargetIds(update, currentClient.userID),
              ),
            )
            .cancel,
      );
    }
    if (PlatformInfos.isMacOS) {
      _subscriptions.keep(
        name,
        'dockBadge',
        () => currentClient.onSync.stream
            .listen((_) => _updateMacosDock())
            .cancel,
      );
    }
    _subscriptions.keep(name, 'expiredMutes', () {
      final lifter = ExpiredMutesLifter(
        ref.read(liftExpiredMutesUseCaseProvider(currentClient)),
        onFailure: (e, s) => _report(e, s, 'expired mutes of $name'),
      );
      return currentClient.onSync.stream.listen((_) => lifter.run()).cancel;
    });
    _subscriptions.keep(name, 'doNotDisturb', () {
      final publishSource = ref.listenManual(
        doNotDisturbPublishSourceProvider(currentClient),
        (_, _) {},
      );
      final publisher = DoNotDisturbPublisher(publishSource.read())..start();
      return () {
        publishSource.close();
        return publisher.cancel();
      };
    });
    _subscriptions.keep(
      name,
      'uiaRequest',
      () => currentClient.onUiaRequest.stream.listen(uiaRequestHandler).cancel,
    );
    _subscriptions.keep(
      name,
      'syncStatus',
      () => currentClient.onSyncStatus.stream
          .listen((update) => _handleSyncStatusUpdate(currentClient, update))
          .cancel,
    );
    _subscriptions.keep(
      name,
      'toDeviceEvent',
      () => currentClient.onToDeviceEvent.stream.listen((deviceEvent) {
        if (deviceEvent.type == TwakeEventTypes.addressBookUpdatedEventType) {
          final senderId = deviceEvent.senderId;
          Logs().d(
            '[MATRIX]: onToDeviceEvent:: addressBookUpdatedEventType: senderDevice = $senderId',
          );
          if (currentClient.deviceID != senderId &&
              currentClient.userID != null) {
            unawaited(
              ref
                  .read(contactSyncServiceProvider(currentClient.userID!))
                  .refresh(),
            );
          }
        }
      }).cancel,
    );
    unawaited(
      currentClient
          .resumePendingSends(ref.read(roomSendQueueServiceProvider))
          .catchError(
            (Object e, StackTrace s) => _report(e, s, 'pending sends of $name'),
          ),
    );
    if (PlatformInfos.isLinux || PlatformInfos.isMacOS) {
      Future<void> initDesktopNotifications() async {
        // Cancelled (a rollback, a logout) before this ran: set nothing up.
        if (!_subscriptions.isOpen(name)) return;
        // `keep` starts nothing for a name that was closed meanwhile.
        if (PlatformInfos.isMacOS) {
          unawaited(
            macosNotifications?.requestPermission().catchError(
              (Object e, StackTrace s) =>
                  _report(e, s, 'notification permission'),
            ),
          );
          _subscriptions.keep(
            name,
            'notificationClear',
            () => currentClient.onSync.stream
                .listen(
                  (_) => clearReadMacosNotifications(currentClient).catchError(
                    (Object e, StackTrace s) =>
                        _report(e, s, 'notification clear'),
                  ),
                )
                .cancel,
          );
        }
        _subscriptions.keep(
          name,
          'notification',
          () => currentClient.onEvent.stream
              .where(
                (e) =>
                    e.type == EventUpdateType.timeline &&
                    EventTypeRules.messageContentTypes.contains(
                      e.content['type'],
                    ) &&
                    e.content['sender'] != currentClient.userID,
              )
              .listen((e) {
                if (!PlatformInfos.isMacOS) return showLocalNotification(e);
                unawaited(
                  showMacosNotification(currentClient, e).catchError(
                    (Object err, StackTrace s) =>
                        _report(err, s, 'notification of $name'),
                  ),
                );
              })
              .cancel,
        );
      }

      // On a warm start the first sync may already have happened before this
      // listener attaches, so onSync.stream.first would never fire and the
      // notification setup would silently be skipped. Run immediately if
      // already synced.
      if (currentClient.prevBatch != null) {
        await initDesktopNotifications();
      } else {
        // Waits for a sync that may never come: the wait is cancelled with the
        // other subscriptions of the client.
        _subscriptions.keepOnce(
          name,
          'firstSync',
          currentClient.onSync.stream,
          () => initDesktopNotifications().catchError(
            (Object e, StackTrace s) => _report(e, s, 'notifications of $name'),
          ),
        );
      }
    }
  }

  void _handleSyncStatusUpdate(Client client, SyncStatusUpdate update) {
    if (client == clientOrNull &&
        _homeserverCheckLog.needsRefreshAfterSync(client, update.status)) {
      unawaited(
        _getHomeserverInformation(client).catchError(
          (Object e, StackTrace s) =>
              _report(e, s, 'homeserver refresh after sync'),
        ),
      );
    }
    if (update.status != SyncStatus.error || update.error == null) return;

    _captureSyncError(client, update);
  }

  void _captureSyncError(Client client, SyncStatusUpdate update) {
    final error = update.error;
    if (error == null) return;

    final exception = error.exception ?? Exception('Unknown Matrix sync error');
    if (warnIfOffline(
      exception,
      error.stackTrace,
      'MatrixState: sync failed, offline',
    )) {
      return;
    }
    final errorType = exception.runtimeType.toString();
    final throttleKey = '${client.clientName}:$errorType';
    final now = DateTime.now();
    final lastSentAt = _lastSyncErrorSentAt[throttleKey];
    if (lastSentAt != null &&
        now.difference(lastSentAt) < _syncErrorSentryThrottle) {
      return;
    }

    _lastSyncErrorSentAt[throttleKey] = now;
    // ignore: unawaited_futures
    Sentry.captureException(
      Exception('Matrix sync error: $errorType'),
      withScope: (scope) async {
        await scope.setTag('sync_status', update.status.name);
        await scope.setTag('sync_error_type', errorType);
        await scope.setContexts('matrix_sync', {
          'has_prev_batch': client.prevBatch != null,
          'has_sync_value': client.onSync.value != null,
          'is_logged': client.isLogged(),
          'platform': PlatformInfos.clientName,
          'sync_pending': client.syncPending,
        });
      },
    );
  }

  static const _endedOnServer = {
    SessionClearReason.unknownToken,
    SessionClearReason.softLogoutRefreshFailed,
  };

  /// Clients whose last session clear came from the server, until their
  /// logout is handled.
  final Set<String> _sessionsEndedOnServer = {};

  // From the last logout's start until a login, welcome owns the notice.
  bool _lastLogoutStarted = false;

  // Accounts the server ended whose toast is not shown yet.
  final Set<String> _unannouncedServerEnds = {};

  // Accounts whose token the SDK is refreshing after a soft logout.
  final Set<String> _refreshingTokens = {};

  Future<bool> _canRefreshToken(Client client) async {
    try {
      return await ref
          .read(accountClientDataSourceProvider)
          .canRefreshToken(client);
    } catch (e, s) {
      _report(e, s, 'refresh token of ${client.clientName}');
      return true;
    }
  }

  Future<void> _listenLoginStateChanged(LoginState state, Client client) async {
    final name = client.clientName;
    if (state == LoginState.loggedIn && _refreshingTokens.remove(name)) {
      if (ref.read(activeMatrixClientProvider) == client) {
        setUpAuthorization(client);
      }
      return;
    }
    if (state == LoginState.loggedOut) _refreshingTokens.remove(name);
    // The SDK refreshes the token: `loggedIn` follows, or `loggedOut` once it
    // clears the session. Without a refresh token it never clears it.
    if (state == LoginState.softLoggedOut) {
      _refreshingTokens.add(name);
      if (await _canRefreshToken(client)) return;
      _refreshingTokens.remove(name);
    }
    final clearedByServer = _sessionsEndedOnServer.remove(client.clientName);
    // A soft logout here cannot be refreshed: the app leaves the account.
    final endedOnServer =
        state == LoginState.softLoggedOut ||
        (clearedByServer && state == LoginState.loggedOut);
    if (state == LoginState.loggedIn) _lastLogoutStarted = false;
    if (state != LoginState.loggedIn) _homeserverCheckLog.forget(client);
    if (_quietLogouts.consume(client.clientName, state)) return;
    _updateMacosDock(loggedOut: state == LoginState.loggedIn ? null : client);
    if (state != LoginState.loggedIn) publishShareTargets(loggedOut: client);
    final loggedInWithMultipleClients = accountClients.length > 1;
    if (loggedInWithMultipleClients && state != LoginState.loggedIn) {
      await _handleLogoutWithMultipleAccount(
        state,
        client,
        endedOnServer: endedOnServer,
      );
    } else {
      if (state == LoginState.loggedIn) {
        Logs().v('[MATRIX]:_listenLoginStateChanged:: First Log in successful');
        // Not awaited: the session queues this behind a rollback that is
        // cancelling this very listener, and cancelling waits for the handlers.
        // The session never throws and is awaited by its own queue.
        unawaited(_handleFirstLoggedIn(client, state));
      } else {
        Logs().v('[MATRIX]:_listenLoginStateChanged:: Last Log out successful');
        await _handleLastLogout(
          loggedOut: client,
          endedOnServer: endedOnServer,
        );
      }
    }
  }

  Future<void> _handleLogoutWithMultipleAccount(
    LoginState state,
    Client currentClient, {
    required bool endedOnServer,
  }) async {
    waitForFirstSync = false;
    try {
      await _removePush(currentClient);
    } catch (e, s) {
      _report(e, s, 'push removal of ${currentClient.clientName}');
    }
    await _removeLoggedOutAccount(
      state,
      currentClient,
      endedOnServer: endedOnServer,
    );
  }

  /// Push registration of an account that goes away: the keychain sync of iOS,
  /// the pusher (it needs a session that is still open) and, on web, the
  /// pusher of this account only: the shared browser subscription stays for
  /// the accounts still signed in. Throws when a pusher cannot be deleted.
  Future<void> _removePush(Client target) async {
    if (PlatformInfos.isIOS) {
      await backgroundPush?.cancelKeychainSyncForClient(target);
    }
    if (PlatformInfos.isMobile && target.isLogged()) {
      await backgroundPush?.removePusherForClient(target);
    }
  }

  /// Pusher deletions that failed before the last exit run again now, for the
  /// accounts whose session is still open; a record whose account is gone
  /// cannot be retried and is dropped. Each runs on its own: a failing drop
  /// does not hold the retries back.
  Future<void> _retryPendingPushRemovalsFromLastRun() =>
      Future.wait([_retryRetryablePushRemovals(), _dropStalePushRemovals()]);

  Future<void> _retryRetryablePushRemovals() async {
    final registry = ref.read(accountClientRegistryProvider);
    try {
      final retryable = await ref
          .read(retryablePushRemovalsUseCaseProvider)
          .execute();
      for (final id in retryable) {
        final pending = registry[id];
        if (pending != null) await _pushController.removeBeforeLogout(pending);
      }
    } catch (e, s) {
      _report(e, s, 'retry of the pending pusher deletions');
    }
  }

  Future<void> _dropStalePushRemovals() async {
    try {
      await ref.read(prunePendingPushRemovalsUseCaseProvider).execute();
    } catch (e, s) {
      _report(e, s, 'drop of the stale pusher deletion records');
    }
  }

  /// Removes the account that logged out. Every step (the wait for a switch,
  /// the subscriptions, the removal, holding the account as unavailable, the
  /// record that survives a restart, the effects of the change) runs again on
  /// its own when it fails, in the background and after a restart, until it
  /// works; meanwhile the account is listed as unavailable and cannot be
  /// switched to.
  Future<void> _removeLoggedOutAccount(
    LoginState state,
    Client currentClient, {
    bool announce = true,
    bool endedOnServer = false,
  }) async {
    if (announce && endedOnServer) {
      _unannouncedServerEnds.add(currentClient.clientName);
    }
    await _logoutRemovals.remove(
      currentClient.clientName,
      LogoutRemovalPlan(
        id: currentClient.clientName,
        accounts: ref.read(accountsProvider.notifier),
        isActive: () => ref.read(activeMatrixClientProvider) == currentClient,
        cancelSubscriptions: () => _cancelSubs(currentClient.clientName),
        activateReplacement: () => _activateAfterLogout(
          state,
          currentClient,
          endedOnServer: endedOnServer,
        ),
        rebindPush: () async => _rebindPushFrom(currentClient),
        announce: announce
            ? () => _announceLogout(currentClient, endedOnServer: endedOnServer)
            : null,
      ).steps,
      _report,
    );
  }

  /// The accounts whose removal did not finish before the app was closed are
  /// removed again now, and again in the background until it works. They stay
  /// listed even when nobody is logged in, so the state is the list to read.
  void _retryPendingRemovalsFromLastRun() {
    final registry = ref.read(accountClientRegistryProvider);
    for (final account in ref.read(accountsProvider).accounts) {
      if (account.status != AccountStatus.unavailable) continue;
      final pending = registry[account.id];
      if (pending == null) continue;
      unawaited(
        _removeLoggedOutAccount(LoginState.loggedOut, pending, announce: false),
      );
    }
    unawaited(_retryRecordedDiscardsFromLastRun());
  }

  /// Candidates of a rolled-back login whose storage is still there are
  /// deleted again now, and in the background until it works.
  Future<void> _retryRecordedDiscardsFromLastRun() async {
    try {
      await _rollbackRemovals.retryRecordedDiscards();
    } catch (e, s) {
      _report(e, s, 'retry of the recorded candidate discards');
    }
  }

  Future<void> _announceLogout(
    Client loggedOut, {
    required bool endedOnServer,
  }) async {
    final account = _contactOwners[loggedOut.clientName];
    await _clearContactsOf(loggedOut);
    if (!mounted) return;
    if (_lastLogoutStarted) return;
    _unannouncedServerEnds.remove(loggedOut.clientName);
    // The update gate removes the navigator: no toast, the rest goes on.
    final routerContext = TwakeApp.routerKey.currentContext;
    if (routerContext == null) return;
    final l10n = L10n.of(context)!;
    TwakeSnackBar.show(
      routerContext,
      !endedOnServer
          ? l10n.oneClientLoggedOut
          : account == null
          ? l10n.sessionEndedOnServer
          : l10n.accountSessionEndedOnServer(account),
      kind: endedOnServer ? TwakeToastKind.error : null,
    );
  }

  /// The active account is gone or held: the account that takes its place
  /// gets the shared effects, or, with none logged in, the app goes where the
  /// last logout goes.
  ///
  /// [navigate] is false for a rolled-back login: the screen the user retries
  /// on stays, only the shared state moves to the replacement.
  Future<void> _activateAfterLogout(
    LoginState state,
    Client currentClient, {
    bool navigate = true,
    bool endedOnServer = false,
  }) async {
    if (ref.read(accountsProvider) is NoAccount) {
      await _handleLastLogout(
        loggedOut: currentClient,
        endedOnServer: endedOnServer,
      );
      return;
    }
    // Waits for a switch that started meanwhile: applying the replacement
    // now would overtake it. Read after the wait, a switch may have replaced
    // it.
    await _switchCoordinator.activateCurrent();
    final newActiveClient = client;
    _rebindPushFrom(currentClient);
    Logs().v(
      '[MATRIX]:_handleLogoutWithMultipleAccount:: Log out Client ${currentClient.clientName} successful',
    );
    if (navigate && state != LoginState.loggedIn) {
      TwakeApp.router.go(
        '/rooms',
        extra: LogoutBodyArgs(newActiveClient: newActiveClient),
      );
    }
  }

  /// Push serves one account: when it serves [departed], the active account
  /// gets its pusher now. This holds whether [departed] was the active account
  /// or not.
  void _rebindPushFrom(Client departed) {
    final active = clientOrNull;
    if (PlatformInfos.isMobile && active != null && active.isLogged()) {
      backgroundPush?.rebindFrom(departed, active);
    }
  }

  /// Makes a failure visible. `Logs().wtf` is what the error reporting picks
  /// up (`SentryLogger`), so it is sent once.
  void _report(Object error, StackTrace stackTrace, String what) =>
      _reportFailure(error, stackTrace, 'MatrixState: $what');

  /// A new session opened for [id]: a pusher deletion kept from the session
  /// before would run against this one, so it is dropped with its record.
  Future<void> _dropKeptPushRemoval(String id) async {
    if (!_pushRemovals.forget(id)) return;
    try {
      await ref.read(accountRepositoryProvider).clearPushRemovalPending(id);
    } catch (e, s) {
      _report(e, s, 'record of the dropped pusher deletion of $id');
    }
  }

  Future<void> _signOut(String id, {required bool quiet}) async {
    final client = ref.read(accountClientRegistryProvider)[id];
    if (client == null || !client.isLogged()) return;
    if (quiet) _quietLogouts.announce(id);
    await client.logout();
  }

  Future<void> _handleFirstLoggedIn(
    Client newActiveClient,
    LoginState loginState,
  ) async {
    await _dropKeptPushRemoval(newActiveClient.clientName);
    await ref
        .read(loginSessionsProvider)
        .onLoggedIn(newActiveClient, loginState);
  }

  Future<void> _deletePersistActiveAccount() async {
    try {
      await ref.read(accountRepositoryProvider).clearPersistedActiveAccount();
      Logs().d(
        'MatrixState::_handleLogoutWithMultipleAccount: Delete persist active account success',
      );
    } catch (e, s) {
      Logs().wtf('MatrixState::_handleLogoutWithMultipleAccount: Error', e, s);
    }
  }

  Future<void> _cancelSubs(String name) async {
    // The listener goes first: a failing cancel below must not leave it live.
    await _subscriptions.cancel(name);
  }

  /// Makes the push service serve the active client once it is logged in: it
  /// creates the service, or, when the one that exists did not set push up
  /// (the boot had nobody logged in, or the last account logged out since),
  /// binds it to this client. A boot with no logged-in account has nothing to
  /// push for, so the service is never bound to a client that cannot receive
  /// push. Returns true when it set push up for the active client.
  bool _ensureBackgroundPush() {
    final pushClient = clientOrNull;
    if (!PlatformInfos.isMobile ||
        pushClient == null ||
        !pushClient.isLogged()) {
      return false;
    }
    final existing = backgroundPush;
    if (existing != null) {
      if (existing.isSetUp) return false;
      existing.rebind(pushClient);
      return true;
    }
    backgroundPush = BackgroundPush(
      this,
      pushClient,
      onFcmError: (errorMsg, {Uri? link}) async {
        final result = await showOkCancelAlertDialog(
          barrierDismissible: true,
          context: context,
          title: L10n.of(context)!.oopsSomethingWentWrong,
          message: errorMsg,
          okLabel: link == null ? L10n.of(context)!.ok : L10n.of(context)!.help,
          cancelLabel: L10n.of(context)!.doNotShowAgain,
        );
        if (result == OkCancelResult.ok && link != null) {
          UrlLauncher(context, url: link.toString()).openUrlInAppBrowser();
        }
        if (result == OkCancelResult.cancel) {
          await store.setItemBool(SettingKeys.showNoGoogle, true);
        }
      },
    );
    return true;
  }

  Future<void> initMatrix() async {
    // Display the app lock
    if (PlatformInfos.isMobile) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ([TargetPlatform.linux].contains(Theme.of(context).platform)
                ? SharedPreferences.getInstance().then(
                    (prefs) => prefs.getString(SettingKeys.appLockKey),
                  )
                : secureStorage.read(key: SettingKeys.appLockKey))
            .then((lock) {
              if (lock?.isNotEmpty ?? false) {
                AppLock.of(context)!.enable();
                AppLock.of(context)!.showLockScreen();
              }
            });
      });
    }

    unawaited(_deleteExpiredCachedFiles());

    _initWithStore();

    for (final c in accountClients) {
      Logs().d('MatrixState::initMatrix: ${c.clientName} calling registerSubs');
      try {
        await _registerSubs(c.clientName);
      } catch (e, s) {
        _report(e, s, 'subscriptions of ${c.clientName}');
      }
      _rememberContactOwner(c);
    }
    _retryPendingRemovalsFromLastRun();

    await _retrieveLocalToMConfiguration();

    // Refresh only once the ToM URL/token of the restored account are applied:
    // the ToM sources would otherwise fail and put their contacts in cooldown.
    // A logged-out client (fresh install) has no userID yet; its first
    // refresh runs in _handleFirstLoggedIn once the login completes.
    final initialUserId = clientOrNull?.userID;
    if (initialUserId != null) {
      unawaited(ref.read(contactSyncServiceProvider(initialUserId)).refresh());
    }

    _ensureBackgroundPush();
    // After the push set-up started: before it, no pusher can be deleted.
    unawaited(_retryPendingPushRemovalsFromLastRun());

    createVoipPlugin();

    // Set up sharing intent stream listeners (Part 2)
    // This happens immediately when app opens, regardless of login state
    await _setupSharingStreamsOnce();
  }

  @override
  void createVoipPlugin() async {
    // if (await store.getItemBool(SettingKeys.experimentalVoip) == false) {
    //   voipPlugin = null;
    //   return;
    // }
    // voipPlugin = webrtcIsSupported ? VoipPlugin(client) : null;
  }

  Future<ToMConfigurations?> getTomConfigurations(String userID) async {
    try {
      final tomConfigurationRepository = ref.read(
        tomConfigurationsRepositoryProvider,
      );
      final toMConfigurations = await tomConfigurationRepository
          .getTomConfigurations(userID);
      return toMConfigurations;
    } catch (e, s) {
      Logs().wtf('MatrixState::_getTomConfigurations:', e, s);
    }
    return null;
  }

  Future<FederationConfigurations?> getFederationConfigurations(
    String userId,
  ) async {
    try {
      final federationConfigurationRepository = ref.read(
        federationConfigurationsRepositoryProvider,
      );
      final federationConfigurations = await federationConfigurationRepository
          .getFederationConfigurations(userId);
      return federationConfigurations;
    } catch (e, s) {
      Logs().wtf('MatrixState::_getFederationConfigurations:', e, s);
    }
    return null;
  }

  /// Applies the stored ToM configuration of [forClient], or of the active
  /// account when none is given. During a switch the active account is still
  /// the one being left, so the switch passes its target and its [token].
  Future<void> _retrieveLocalToMConfiguration([
    Client? forClient,
    SwitchToken? token,
  ]) async {
    final account = forClient ?? clientOrNull;
    if (account == null) return;
    if (account.userID == null) return;

    // Matrix APIs must remain available even when no optional ToM
    // configuration has been stored for the current user yet.
    setUpAuthorization(account);
    if (account.homeserver != null) {
      _setUpHomeServer(account.homeserver!);
    }

    try {
      final toMConfigurations =
          await getTomConfigurations(account.userID!) ??
          await _discoverFreshInstallToMConfiguration(account, token);
      if (!_stillApplies(account, token)) return;
      if (toMConfigurations == null) {
        // No ToM server for this account: drop any configuration left over
        // from a previously active account (multi-account switch).
        _setUpToMServer(null);
        _setUpIdentityServer(null);
        return;
      }
      setUpToMServices(
        toMConfigurations.tomServerInformation,
        toMConfigurations.identityServerInformation,
        forClient: account,
      );
    } catch (e, s) {
      Logs().wtf('MatrixState::_retrieveToMConfiguration:', e, s);
    }
  }

  /// Fresh-install bootstrap: no ToM configuration has been stored for the
  /// current account yet, so the active homeserver discovery is the source of
  /// truth. When a ToM server is discovered, the configuration is persisted
  /// so later boots stay local-only. Returns `null` for non-ToM accounts, and
  /// when a newer switch took over meanwhile: the shared summary then belongs
  /// to that other account and must not be stored for [client].
  Future<ToMConfigurations?> _discoverFreshInstallToMConfiguration(
    Client client, [
    SwitchToken? token,
  ]) async {
    await _getHomeserverInformation(client, token);
    if (!_stillApplies(client, token)) return null;
    final tomServer = loginHomeserverSummary?.tomServer;
    if (tomServer == null) return null;

    final discovery = loginHomeserverSummary?.discoveryInformation;
    final toMConfigurations = ToMConfigurations(
      tomServerInformation: tomServer,
      identityServerInformation: discovery?.mIdentityServer,
      authUrl: loginHomeserverSummary?.ssoIssuer,
    );
    await ref
        .read(loginConfigurationPersisterProvider)
        .restoreToMOrLog(client, toMConfigurations);
    return toMConfigurations;
  }

  void setUpToMServices(
    ToMServerInformation tomServer,
    IdentityServerInformation? identityServer, {
    Client? forClient,
  }) {
    Logs().d(
      'MatrixState::setUpToMServices: $tomServer, ${identityServer?.baseUrl}',
    );
    _setUpToMServer(tomServer);
    // The interceptor is shared by the accounts: an account without identity
    // server must not keep the one of the account before, which would get its
    // token.
    _setUpIdentityServer(identityServer);
    final working = forClient ?? _workingClient;
    setUpAuthorization(working);
    if (working.homeserver != null) {
      _setUpHomeServer(working.homeserver!);
    }
  }

  Future<void> setUpToMServicesInLogin(
    Client client, [
    HomeserverSummary? summary,
    String? loginType,
  ]) async {
    // Without the summary of its login, the active account's would be saved
    // for this one.
    final loginSummary = summary;
    final tomServer = loginSummary?.tomServer;
    Logs().d('MatrixState::setUpToMServicesInLogin: $tomServer');
    if (tomServer != null) {
      _setUpToMServer(tomServer);
    }
    final identityServer = loginSummary?.discoveryInformation?.mIdentityServer;
    final homeServer =
        loginSummary?.discoveryInformation?.mHomeserver.baseUrl ??
        client.homeserver;
    if (identityServer != null) {
      _setUpIdentityServer(identityServer);
    }
    if (homeServer != null) {
      _setUpHomeServer(homeServer);
    }
    // Before the save: a save that fails must not leave the account without
    // its authorization.
    setUpAuthorization(client);
    if (tomServer != null) {
      await ref
          .read(loginConfigurationPersisterProvider)
          .saveToM(
            client,
            ToMConfigurations(
              tomServerInformation: tomServer,
              identityServerInformation: identityServer,
              authUrl: loginSummary?.ssoIssuer,
              loginType: loginType,
            ),
          );
    }
  }

  /// The shared state of the app when no account is logged in: no ToM, identity
  /// or home server, no authorization.
  void _clearSharedLoginState() {
    _setUpToMServer(null);
    for (final name in [
      NetworkDI.identityServerUrlInterceptorName,
      NetworkDI.homeServerUrlInterceptorName,
    ]) {
      ref.read(dynamicUrlInterceptorsProvider(name)).changeBaseUrl(null);
    }
    ref.read(authorizationInterceptorProvider).accessToken = null;
  }

  Future<void> setUpFederationServicesInLogin(
    Client client, [
    HomeserverSummary? summary,
  ]) async {
    final loginSummary = summary;
    final federationSever = loginSummary?.federationServer;
    final identityServer = loginSummary?.discoveryInformation?.mIdentityServer;
    Logs().d('MatrixState::setUpFederationServicesInLogin: $federationSever');

    if (federationSever != null) {
      await ref
          .read(loginConfigurationPersisterProvider)
          .saveFederation(
            client,
            FederationConfigurations(
              fedServerInformation: federationSever,
              identityServerInformation: identityServer,
            ),
          );
    }
  }

  Future<void> tryToGetFederationConfigurations() async {
    if (clientOrNull == null) return;
    if (client.userID == null) return;
    try {
      final federationConfigurationRepository = ref.read(
        federationConfigurationsRepositoryProvider,
      );
      final federationConfigurations = await federationConfigurationRepository
          .getFederationConfigurations(client.userID!);

      if (federationConfigurations.fedServerInformation.hasBaseUrls) {
        Logs().d(
          'MatrixState::tryToGetFederationConfigurations: ${federationConfigurations.fedServerInformation}',
        );
        return;
      }

      await _tryStoreFederationConfiguration();
    } catch (e, s) {
      Logs().wtf('MatrixState::tryToGetFederationConfigurations:', e, s);

      if (e is FederationConfigurationNotFound) {
        Logs().wtf(
          'MatrixState::tryToGetFederationConfigurations: FederationConfigurationNotFound',
          e,
          s,
        );

        await _tryStoreFederationConfiguration();
      }
    }
  }

  Future<void> _tryStoreFederationConfiguration() async {
    try {
      final wellKnown = loginHomeserverSummary?.discoveryInformation;
      if (wellKnown == null) return;

      Logs().d('MatrixState::_tryStoreFederationConfiguration: $wellKnown');

      final fedServerJson = wellKnown
          .additionalProperties[FederationServerInformation.fedServerKey];

      if (fedServerJson is! Map<String, dynamic>) return;

      final federationConfigurationRepository = ref.read(
        federationConfigurationsRepositoryProvider,
      );

      await federationConfigurationRepository.saveFederationConfigurations(
        client.userID!,
        FederationConfigurations(
          fedServerInformation: FederationServerInformation.fromJson(
            fedServerJson,
          ),
        ),
      );
    } catch (e, s) {
      Logs().wtf('MatrixState::_tryStoreFederationConfiguration:', e, s);
    }
  }

  void setUpAuthorization(Client client) {
    final authorizationInterceptor = ref.read(authorizationInterceptorProvider);
    Logs().d(
      'MatrixState::setUpAuthorization: accessToken '
      '${client.accessToken == null ? 'cleared' : 'set'}',
    );
    authorizationInterceptor.accessToken = client.accessToken;
  }

  void _setUpToMServer(ToMServerInformation? tomServer) {
    final tomServerUrlInterceptor = ref.read(tomServerUrlInterceptorProvider);
    Logs().d(
      'MatrixState::_setUpToMServer: ${tomServerUrlInterceptor.hashCode}',
    );
    tomServerUrlInterceptor.changeBaseUrl(tomServer?.baseUrl?.toString());
  }

  void _setUpHomeServer(Uri homeServerUri) {
    final homeServerUrlInterceptor = ref.read(
      dynamicUrlInterceptorsProvider(NetworkDI.homeServerUrlInterceptorName),
    );
    Logs().d(
      'MatrixState::_setUpHomeServer: ${homeServerUrlInterceptor.baseUrl}',
    );
    homeServerUrlInterceptor.changeBaseUrl(homeServerUri.toString());
  }

  void _setUpIdentityServer(IdentityServerInformation? identityServer) {
    final identityServerUrlInterceptor = ref.read(
      dynamicUrlInterceptorsProvider(
        NetworkDI.identityServerUrlInterceptorName,
      ),
    );
    Logs().d(
      'MatrixState::_setUpIdentityServer: ${identityServerUrlInterceptor.hashCode}',
    );
    identityServerUrlInterceptor.changeBaseUrl(
      identityServer?.baseUrl.toString(),
    );
  }

  /// A token that went stale means a newer switch owns the shared state: the
  /// body stops before its next write. Without a token the call is not part
  /// of a switch and always writes.
  bool _isCurrent(SwitchToken? token) => token?.isCurrent ?? true;

  /// Whether a read of [client] that began with [token] still applies. The
  /// boot has no token: it applies only while [client] is still the account
  /// the app is on, or the one a switch is moving to.
  bool _stillApplies(Client client, SwitchToken? token) =>
      _isCurrent(token) &&
      (token != null || (_switchCoordinator.target ?? clientOrNull) == client);

  Future<void> _setUpToMServicesWhenChangingActiveClient(
    Client? client, [
    SwitchToken? token,
  ]) async {
    Logs().d(
      'Matrix::_setUpToMServicesWhenChangingActiveClient: Old twakeSupported - $twakeSupported',
    );
    if (client == null || client.userID == null) return;
    try {
      final toMConfigurations = await getTomConfigurations(client.userID!);
      if (!_isCurrent(token)) return;
      Logs().d(
        'Matrix::_setUpToMServicesWhenChangingActiveClient: toMConfigurations - $toMConfigurations',
      );
      if (toMConfigurations == null) {
        await _retrieveLocalToMConfiguration(client, token);
      } else {
        setUpToMServices(
          toMConfigurations.tomServerInformation,
          toMConfigurations.identityServerInformation,
          forClient: client,
        );
      }
    } catch (e, s) {
      if (!_isCurrent(token)) return;
      _setUpToMServer(null);
      _setUpIdentityServer(null);
      setUpAuthorization(client);
      Logs().wtf(
        'Matrix::_setUpToMServicesWhenChangingActiveClient: error',
        e,
        s,
      );
    }
    Logs().d(
      'Matrix::_setUpToMServicesWhenChangingActiveClient: New twakeSupported - $twakeSupported',
    );
  }

  Future<void> retrievePersistedActiveClient() async {
    try {
      await _switchCoordinator.activateCurrent();
    } catch (e, s) {
      Logs().wtf('Matrix::_retrievePersistedActiveAccount(): Error', e, s);
    }
  }

  Future<void> _getUserInfoWithActiveClient(
    Client newClient, [
    SwitchToken? token,
  ]) async {
    final userId = newClient.userID;
    if (userId == null) return;
    final lookup = ++_languageLookups;
    final languages = ref.read(languageCacheManagerProvider);
    String? serverLanguage;
    var answered = false;
    try {
      final result = await ref
          .read(userInfoRepositoryProvider)
          .getUserInfo(Uri.encodeComponent(userId));
      serverLanguage = result.language;
      answered = true;
    } catch (e, s) {
      Logs().wtf('Matrix::_getUserInfoWithActiveClient(): Error', e, s);
      try {
        serverLanguage = await languages.getSharedLanguage(userId);
      } catch (e, s) {
        Logs().e('Matrix::_getUserInfoWithActiveClient(): Kept language', e, s);
      }
    }
    if (!_isCurrent(token) || !_claimLanguageWrite(lookup)) return;
    if (answered) await _keepSharedLanguage(userId, serverLanguage);
    if (!_isCurrent(token) || _languageWrittenBy != lookup) return;
    await _applyInitialLocale(token, lookup, serverLanguage: serverLanguage);
  }

  int _languageLookups = 0;
  int _languageWrittenBy = 0;

  /// A lookup answered after a newer one already wrote must not undo it.
  bool _claimLanguageWrite(int lookup) {
    if (lookup < _languageWrittenBy) return false;
    _languageWrittenBy = lookup;
    return true;
  }

  Future<void> _keepSharedLanguage(String userId, String? language) async {
    try {
      await ref
          .read(languageCacheManagerProvider)
          .persistSharedLanguage(userId, language);
    } catch (e, s) {
      Logs().e('Matrix::_keepSharedLanguage(): Error', e, s);
    }
  }

  Future<void> _refreshSharedLanguage(Client client) async {
    final userId = client.userID;
    // Until its effects are applied, the ToM token and server may be another
    // account's.
    if (userId == null || !_switchCoordinator.isAppliedTo(client)) return;
    final lookup = ++_languageLookups;
    bool stillApplies() =>
        mounted && _languageWrittenBy == lookup && _stillApplies(client, null);
    try {
      final result = await ref
          .read(userInfoRepositoryProvider)
          .getUserInfo(Uri.encodeComponent(userId), refresh: true);
      if (!mounted ||
          !_stillApplies(client, null) ||
          !_claimLanguageWrite(lookup)) {
        return;
      }
      await _keepSharedLanguage(userId, result.language);
      final shared = LocalizationService.supportedLocaleOf(result.language);
      if (!stillApplies() || shared == LocalizationService.sharedLocale.value) {
        return;
      }
      final locale = await LocalizationService.resolveInitialLocale(
        context,
        serverLanguage: result.language,
      );
      if (!stillApplies()) return;
      LocalizationService.sharedLocale.value = shared;
      await LocalizationService.applyLocale(locale);
    } catch (e, s) {
      Logs().w('Matrix::_refreshSharedLanguage(): Error', e, s);
    }
  }

  /// Resolves the locale, then applies it only when [token] is still current
  /// and no newer lookup wrote: nothing awaits between the check and the write.
  Future<void> _applyInitialLocale(
    SwitchToken? token,
    int lookup, {
    String? serverLanguage,
  }) async {
    final locale = await LocalizationService.resolveInitialLocale(
      context,
      serverLanguage: serverLanguage,
    );
    if (!_isCurrent(token) || _languageWrittenBy != lookup) return;
    LocalizationService.sharedLocale.value =
        LocalizationService.supportedLocaleOf(serverLanguage);
    await LocalizationService.applyLocale(locale);
  }

  final HomeserverCheckLog _homeserverCheckLog = HomeserverCheckLog();

  /// A summary already held for this homeserver is newer than the cache.
  Future<void> _loadCachedHomeserverInformation(
    Client newClient,
    SwitchToken token,
  ) async {
    final discovery = await newClient.getCachedWellKnown();
    if (discovery == null ||
        !mounted ||
        !_isCurrent(token) ||
        (loginHomeserverSummary?.describes(newClient.homeserver) ?? false)) {
      return;
    }
    loginHomeserverSummary = HomeserverSummary(
      discoveryInformation: discovery,
      versions: GetVersionsResponse(versions: []),
      loginFlows: [],
    );
  }

  Future<void> _getHomeserverInformation(
    Client newClient, [
    SwitchToken? token,
  ]) async {
    Logs().d(
      'Matrix::_getHomeserverInformation: client homeserver = ${newClient.homeserver}',
    );
    final refreshTicket = _homeserverCheckLog.begin(newClient);
    var checkFailed = false;
    final HomeserverSummary? summary;
    try {
      summary = await newClient.fetchHomeserverSummary(
        // A login that makes this account active checked its server just
        // before.
        previous:
            _loginSessions.homeserverSummaryOf(newClient) ??
            loginHomeserverSummary,
        onCheckFailed: () => checkFailed = true,
      );
    } finally {
      _homeserverCheckLog.end(newClient, refreshTicket);
    }

    // The active client may have changed while awaiting: a late result must
    // not overwrite the newer account's summary. A newer refresh of the same
    // client wins over this one for the same reason, and so does a homeserver
    // changed during the fetch.
    if (!mounted ||
        !_isCurrent(token) ||
        (_switchCoordinator.target ?? clientOrNull) != newClient ||
        !_homeserverCheckLog.resultApplies(newClient, refreshTicket)) {
      return;
    }

    _homeserverCheckLog.record(newClient, refreshTicket, failed: checkFailed);
    loginHomeserverSummary = summary;
    Logs().d(
      'Matrix::_getHomeserverInformation: appTwakeInformation ${loginHomeserverSummary?.appTwakeInformation}',
    );
    await _ensureToMServicesFromSummary(newClient, token);
  }

  /// Rebuilds the ToM configuration of an already logged-in session from the
  /// homeserver well-known discovery information.
  ///
  /// The ToM configuration is normally persisted during login. A valid Matrix
  /// session can however outlive that local data (for example when the app
  /// container is reset while the session is kept in the keychain), leaving
  /// the app with `twakeSupported == false`. In that state the ToM URL
  /// interceptor has no host and every `/_twake/*` request fails until the
  /// user logs in again. Re-deriving the configuration from the well-known
  /// keeps the ToM-backed address book working without a new login.
  Future<void> _ensureToMServicesFromSummary(
    Client newClient, [
    SwitchToken? token,
  ]) async {
    if (newClient.userID == null) return;

    final tomServer = loginHomeserverSummary?.tomServer;
    if (tomServer == null) return;
    final ssoIssuer = loginHomeserverSummary?.ssoIssuer;

    final tomServerUrlInterceptor = ref.read(tomServerUrlInterceptorProvider);
    if (tomServerUrlInterceptor.baseUrl == tomServer.baseUrl?.toString()) {
      return;
    }

    final identityServer =
        loginHomeserverSummary?.discoveryInformation?.mIdentityServer;
    Logs().d(
      'MatrixState::_ensureToMServicesFromSummary: restoring ToM configuration '
      'from well-known (${tomServer.baseUrl})',
    );
    setUpToMServices(tomServer, identityServer, forClient: newClient);
    await ref
        .read(loginConfigurationPersisterProvider)
        .restoreToMOrLog(
          newClient,
          ToMConfigurations(
            tomServerInformation: tomServer,
            identityServerInformation: identityServer,
            authUrl: ssoIssuer,
          ),
        );
    if (!_isCurrent(token)) return;
    // The address book may have been synced before the ToM configuration was
    // available, so refresh it now that it is reachable — otherwise the ToM
    // contacts only show up after a manual pull-to-refresh.
    unawaited(
      ref.read(contactSyncServiceProvider(newClient.userID!)).refresh(),
    );
  }

  Future<void> _refreshHomeserverInformation(Client client) async {
    client.applyDefaultHomeserverWithoutSession(AppConfig.homeserver);
    await _getHomeserverInformation(client);
  }

  Future<void> _storePersistActiveAccount(
    Client newClient, [
    SwitchToken? token,
  ]) async {
    if (newClient.userID == null || !_isCurrent(token)) return;
    try {
      Logs().d(
        'Matrix::_storePersistActiveAccount: clientName - ${newClient.clientName}',
      );
      Logs().d(
        'Matrix::_storePersistActiveAccount: userId - ${newClient.userID}',
      );
      await ref
          .read(accountRepositoryProvider)
          .persistActiveAccount(newClient.clientName);
    } catch (e, s) {
      Logs().wtf('Matrix::_storePersistActiveAccount(): Error', e, s);
    }
  }

  Future<void> _deleteDownloadedFiles() async {
    try {
      await DownloadFileExtension.deleteDownloadedFilesAtLastLogout(
        isStillLoggedOut: () =>
            ref.read(accountsProvider) is LastLoggedOut ||
            ref.read(accountsProvider) is NoAccount,
      );
    } catch (e, s) {
      _report(e, s, 'deletion of the downloaded files at the last logout');
    }
  }

  Future<void> _deleteExpiredCachedFiles() async {
    try {
      await ref.read(deleteExpiredCachedFilesUseCaseProvider).execute();
    } catch (e, s) {
      _report(e, s, 'deletion of the expired cached files');
    }
  }

  Future<void> _deleteAllTomConfigurations() async {
    final hiveCollectionToMDatabase = getIt.get<HiveCollectionToMDatabase>();
    await hiveCollectionToMDatabase.clear();
    Logs().d(
      'MatrixState::_deleteAllTomConfigurations: Delete ToM database success',
    );
  }

  /// The replaced screens read the client that the last logout drops.
  Future<void> _leaveLoggedInScreens(String location, {Object? extra}) async {
    TwakeApp.router.go(location, extra: extra);
    try {
      await _coveredRoutesUnmounted().timeout(_leaveScreensTimeout);
    } on TimeoutException catch (e, s) {
      // Without frames (app in the background) the wait is expected to expire.
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _report(e, s, 'screens behind login still mounted at the last logout');
      } else {
        Logs().w(
          'MatrixState::_leaveLoggedInScreens: still covered after '
          '$_leaveScreensTimeout',
        );
      }
    }
  }

  static const _leaveScreensTimeout = Duration(seconds: 2);

  Future<void> _coveredRoutesUnmounted() async {
    await SchedulerBinding.instance.endOfFrame;
    final entering = _topRoute();
    final animation = entering is TransitionRoute ? entering.animation : null;
    if (animation != null && !animation.isCompleted) {
      final settled = Completer<void>();
      void onStatus(AnimationStatus status) {
        if (!status.isAnimating && !settled.isCompleted) settled.complete();
      }

      animation.addStatusListener(onStatus);
      try {
        await settled.future;
      } finally {
        animation.removeStatusListener(onStatus);
      }
    }
    // Covered routes unmount on the frame after the entering one turns opaque.
    await SchedulerBinding.instance.endOfFrame;
  }

  /// `popUntil` with a predicate that is true at once pops nothing.
  Route<dynamic>? _topRoute() {
    Route<dynamic>? top;
    TwakeApp.routerKey.currentState?.popUntil((route) {
      top = route;
      return true;
    });
    return top;
  }

  Future<void> _handleLastLogout({
    required Client loggedOut,
    bool endedOnServer = false,
  }) async {
    waitForFirstSync = false;
    _lastLogoutStarted = true;
    publishShareTargets(loggedOut: loggedOut);
    // Clear first: the last logout rebuilds the contact services, and the wipe
    // must run behind the refresh of the instance that owns it.
    await _clearContactsOf(loggedOut);
    // Nobody is logged in: the next login sets push up again.
    backgroundPush?.forgetSetup();
    if (PlatformInfos.isIOS) {
      try {
        await backgroundPush?.cancelKeychainSyncForClient(loggedOut);
      } catch (e, s) {
        _report(e, s, 'keychain sync cancel of ${loggedOut.clientName}');
      }
    }
    Sentry.configureScope((scope) => scope.setUser(null));
    await _deletePersistActiveAccount();
    final sessionEnded = endedOnServer || _unannouncedServerEnds.isNotEmpty;
    _unannouncedServerEnds.clear();
    await _leaveLoggedInScreens(
      HomeTwakeWelcomeRoute(sessionEnded: sessionEnded).location,
    );
    final accounts = ref.read(accountsProvider);
    if (accounts is Active && accounts.accounts.length == 1) {
      // A switch or a removal can change the state between the check and the
      // write, which then refuses: the logout goes on, the state is reported.
      try {
        await ref.read(accountsProvider.notifier).logoutLast();
      } catch (e, s) {
        _report(e, s, 'last logout of ${loggedOut.clientName}');
      }
    } else if ((accounts is Active || accounts is Switching) &&
        accounts.accounts.any((a) => a.id == loggedOut.clientName)) {
      // Another account logged in during the wait: leave as one of several.
      await _removeLoggedOutAccount(
        LoginState.loggedOut,
        loggedOut,
        announce: false,
      );
    }
    if (ref.read(accountsProvider) case Active() || Switching()) {
      _lastLogoutStarted = false;
    }
    // An account that logged in during the wait owns the ToM data now.
    if (ref.read(accountsProvider) case LastLoggedOut() || NoAccount()) {
      // Files are kept by event id, which no account owns.
      await _deleteDownloadedFiles();
      if (ref.read(accountsProvider) case LastLoggedOut() || NoAccount()) {
        await _deleteAllTomConfigurations();
      }
    }
  }

  /// Stops the phonebook lookup in progress (logout, account switch): its
  /// results belong to the account that started it.
  @override
  Future<void> cancelContactsLookup() =>
      ref.read(phonebookResolverProvider).cancel();

  /// Matrix ID of each signed-in client, by client name. The SDK forgets the
  /// user ID of a client when it logs out, but the contacts it owned must still
  /// be wiped from the store.
  final Map<String, String> _contactOwners = <String, String>{};

  void _rememberContactOwner(Client client) {
    final userId = client.userID;
    if (userId != null) _contactOwners[client.clientName] = userId;
  }

  /// Logout: stops the lookup and removes the account's contacts from the
  /// local store.
  Future<void> _clearContactsOf(Client loggedOutClient) async {
    await cancelContactsLookup();
    final owner =
        _contactOwners.remove(loggedOutClient.clientName) ??
        loggedOutClient.userID;
    if (owner == null) return;
    try {
      await ref.read(contactSyncServiceProvider(owner)).clear();
    } catch (exception, stackTrace) {
      Logs().e('MatrixState::_clearContactsOf', exception, stackTrace);
    }
  }

  void handleShowQrCodeDownload(bool show) {
    showQrCodeDownload.value = show;
  }

  /// Sets up the audio player with auto-dispose listener when playback completes.
  ///
  /// This method should be called after setting up a new audio source.
  /// It automatically cleans up the audio player and resets state when playback finishes.
  void setupAudioPlayerAutoDispose({VoidCallback? onCompleted}) {
    final currentEvent = voiceMessageEvent.value;
    _audioPlayerStateSubscription?.cancel();
    _audioPlayerStateSubscription = audioPlayer.playerStateStream.listen((
      state,
    ) {
      if (state.processingState == ProcessingState.completed) {
        // Guard against clearing state for a different audio
        if (voiceMessageEvent.value?.eventId != currentEvent?.eventId) {
          return;
        }
        voiceMessageEvent.value = null;
        audioPlayer.stop();
        audioPlayer.dispose();
        currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
        onCompleted?.call();
      }
    });
  }

  @override
  Future<void> onConnect() async {
    if (clientOrNull == null) return;
    if (!_homeserverCheckLog.needsRefreshOnConnect(
      client,
      hasSummary: loginHomeserverSummary != null,
    )) {
      return;
    }
    await _refreshHomeserverInformation(client);
  }

  void publishShareTargets({Client? loggedOut}) {
    final clients = accountClients
        .where((c) => c != loggedOut && c.isLogged())
        .toList();
    final targets = pickShareTargets(
      clients,
      DateTime.now(),
      activeClient: clientOrNull,
    );
    final clearAll = shouldClearShareTargets(
      hasAccounts: clients.isNotEmpty,
      hasTargets: targets.isNotEmpty,
      loggedOut: loggedOut != null,
      isIOS: PlatformInfos.isIOS,
    );
    unawaited(
      clearAll
          ? ShareTargetsChannel.clear()
          : ShareTargetsChannel.publish(targets, clients),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) publishShareTargets();
    Logs().i('didChangeAppLifecycleState: AppLifecycleState = $state');
    Logs().i('didChangeAppLifecycleState: currentTime: ${DateTime.now()}');
    if (clientOrNull == null) return;
    final foreground =
        state != AppLifecycleState.detached &&
        state != AppLifecycleState.paused;
    client.backgroundSync = foreground;
    client.syncPresence = foreground ? null : PresenceType.unavailable;
    backgroundPush?.clearAllNotifications();
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshSharedLanguage(client));
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(
        ref
            .read(analyticsServiceProvider.future)
            .then((service) => service?.onBackground()),
      );
    }
  }

  Future<void> initSettings() async {
    try {
      await Future.wait([
        store.getItem(SettingKeys.wallpaper).then((path) async {
          if (path == null) return;
          final file = File(path);
          if (await file.exists()) {
            wallpaper = file;
          }
        }),
        store
            .getItem(SettingKeys.fontSizeFactor)
            .then(
              (value) => AppConfig.fontSizeFactor =
                  double.tryParse(value ?? '') ?? AppConfig.fontSizeFactor,
            ),
        store
            .getItem(SettingKeys.bubbleSizeFactor)
            .then(
              (value) => AppConfig.bubbleSizeFactor =
                  double.tryParse(value ?? '') ?? AppConfig.bubbleSizeFactor,
            ),
        ChatDisplaySettings.load(store),
        store
            .getItemBool(
              SettingKeys.showDirectChatsInSpaces,
              AppConfig.showDirectChatsInSpaces,
            )
            .then((value) => AppConfig.showDirectChatsInSpaces = value),
        store
            .getItemBool(
              SettingKeys.experimentalVoip,
              AppConfig.experimentalVoip,
            )
            .then((value) => AppConfig.experimentalVoip = value),
      ]);
    } catch (e, s) {
      Logs().wtf('MatrixState::initSettings: error', e, s);
    } finally {
      initSettingsCompleter.complete();
    }
  }

  void cancelAudioPlayerAutoDispose() {
    _audioPlayerStateSubscription?.cancel();
    _audioPlayerStateSubscription = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Saved in `initState`: `ref` is not safe to use in `dispose`.
    _loginSessions.release(_loginHost);
    intentFileStreamSubscription?.cancel();
    intentUriStreamSubscription?.cancel();
    // The listeners use this state; the instance stays usable for a later one.
    unawaited(
      _subscriptions.cancelAll().catchError(
        (Object e, StackTrace s) => _report(e, s, 'subscriptions at dispose'),
      ),
    );
    // The keep-alive providers free the removals when the container goes away.
    onClientLoginStateChanged.close();
    // A provider cannot be written while the tree is being finalized.
    final switchEffects = _switchEffects;
    final pushController = _pushController;
    final pushTeardown = _pushTeardown;
    unawaited(
      Future.microtask(() {
        switchEffects.clear(this);
        pushController.clearTeardown(pushTeardown);
      }),
    );
    _httpClientOwner?.httpClient.close();
    backgroundPush?.onRoomSync?.cancel();
    showToMBootstrap.dispose();
    linuxNotifications?.close();
    showQrCodeDownload.dispose();
    _audioPlayerStateSubscription?.cancel();
    audioPlayer.dispose();
    voiceMessageEvent.dispose();
    _cancelSupportChat();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Provider(create: (_) => this, child: widget.child);
  }

  @override
  MatrixState get matrixState => this;
}

class FixedThreepidCreds extends ThreepidCreds {
  FixedThreepidCreds({
    required super.sid,
    required super.clientSecret,
    super.idServer,
    super.idAccessToken,
  });

  @override
  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['sid'] = sid;
    data['client_secret'] = clientSecret;
    if (idServer != null) data['id_server'] = idServer;
    if (idAccessToken != null) data['id_access_token'] = idAccessToken;
    return data;
  }
}

/// The push state `MatrixState` owns, given to `PushRemovalsController`.
class _MatrixPushTeardown implements PushTeardown {
  _MatrixPushTeardown(this._state);

  final MatrixState _state;

  @override
  Future<void> removePush(Client target) => _state._removePush(target);

  @override
  bool get isPushReady =>
      !PlatformInfos.isMobile || (_state.backgroundPush?.hasPushToken ?? false);

  @override
  void report(Object error, StackTrace stackTrace, String what) =>
      _state._report(error, stackTrace, what);
}

/// Gives the login handlers what they need from [MatrixState].
///
/// A login session can outlive the widget, and `State.ref` throws a
/// `StateError` once it is unmounted. What a session asks outside of a `try`
/// (the active client, `report`, `emit`) does not use it. The other members
/// that reach `State.ref` or the context (`switchTo`, `clearEffects`,
/// `activateCurrent`, `signOut`, `removePush`, the set-ups, the sync, the
/// subscriptions) are only called inside a session step that catches and
/// reports the failure, so after the unmount they fail and the session rolls
/// back.
class _MatrixLoginHost implements LoginHost {
  /// Takes the container now, in `initState`, for the reads that need only
  /// the providers.
  _MatrixLoginHost(this._state)
    : _container = ProviderScope.containerOf(_state.context, listen: false);

  final MatrixState _state;
  final ProviderContainer _container;

  @override
  bool isStored(AccountId id) => _container
      .read(accountRepositoryProvider)
      .registeredAccounts()
      .any((a) => a.id == id.value);

  @override
  bool isLoggedIn(AccountId id) =>
      _container.read(accountClientRegistryProvider)[id.value]?.isLogged() ??
      false;

  @override
  Future<void> addAccount(AccountId id) =>
      _container.read(accountsProvider.notifier).addAccount(id);

  @override
  Future<void> removeAccount(AccountId id) async {
    final client = _container.read(accountClientRegistryProvider)[id.value];
    if (client == null) return;
    await _state._rollbackRemovals.removeStored(
      id.value,
      cancelSubscriptions: () => _state._cancelSubs(id.value),
      activateReplacement: () => _state._activateAfterLogout(
        LoginState.loggedOut,
        client,
        navigate: false,
      ),
    );
  }

  @override
  Future<void> logoutLast() =>
      _container.read(accountsProvider.notifier).logoutLast();

  /// Same rule as `MatrixState.client`, read from the container so that it
  /// does not need the widget: the active client, else the first one.
  Client? get _activeOrNull {
    final clients = _container.read(accountClientsProvider);
    if (clients.isEmpty) return null;
    return _container.read(activeMatrixClientProvider) ?? clients.first;
  }

  @override
  Client get activeClient =>
      _activeOrNull ?? (throw StateError('No account is known'));

  @override
  String? get activeClientName => _activeOrNull?.clientName;

  @override
  Client? clientByName(AccountId id) => _container
      .read(accountClientsProvider)
      .firstWhereOrNull((c) => c.clientName == id.value);

  @override
  Future<bool> switchTo(Client client) async {
    final result = await _state.setActiveClient(client);
    // A newer switch took the active place: the account is still stored and
    // logged in, so the login does not fail for it.
    return result.isSuccess || result == SetActiveClientState.superseded;
  }

  @override
  Future<void> applyEffects(Client client) =>
      _state._switchCoordinator.apply(client);

  @override
  Future<void> clearEffects() async => _state._clearSharedLoginState();

  @override
  Future<void> activateCurrent() async {
    await _state._switchCoordinator.activateCurrent();
    // The first login of a boot that had nobody logged in.
    _state._ensureBackgroundPush();
  }

  @override
  Client? get reusableClient => _container.read(loginCandidateProvider);

  @override
  Future<Client> createCandidate() async {
    final account = await _container
        .read(createAccountCandidateUseCaseProvider)
        .execute();
    return _container.read(accountClientRegistryProvider)[account.id]!;
  }

  @override
  String? get pendingCandidateId =>
      _container.read(pendingLoginCandidateProvider);

  @override
  void setPendingCandidate(AccountId? id) =>
      _container.read(pendingLoginCandidateProvider.notifier).set(id?.value);

  @override
  Future<void> discardCandidate(AccountId id) =>
      _state._rollbackRemovals.discardCandidate(id.value);

  @override
  Future<void> signOut(AccountId id, {required bool quiet}) =>
      _state._signOut(id.value, quiet: quiet);

  @override
  void forgetQuiet(AccountId id) => _state._quietLogouts.forget(id.value);

  @override
  StreamSubscription<LoginState> listenLoginState(
    Client client,
    void Function(LoginState state) onState,
  ) => const LoginStateWatcher().watch(
    client.onLoginStateChanged.stream,
    onState,
  );

  @override
  Future<void> cancelSubscriptions(AccountId id) =>
      _state._cancelSubs(id.value);

  @override
  Future<void> registerSubscriptions(AccountId id) =>
      _state._registerSubs(id.value);

  @override
  Future<void> removePush(AccountId id) async {
    final target = _state.getClientByName(id.value);
    if (target == null || !target.isLogged()) return;
    await _state._pushController.removeBeforeLogout(target);
  }

  @override
  HomeserverSummary? get loginHomeserverSummary =>
      _container.read(loginSessionsProvider).homeserverSummary;

  @override
  Future<void> setUpToM(
    Client client,
    HomeserverSummary? summary,
    String? loginType,
  ) => _state.setUpToMServicesInLogin(client, summary, loginType);

  @override
  Future<void> setUpFederation(
    Client client,
    HomeserverSummary? summary,
  ) async {
    await _state.setUpFederationServicesInLogin(client, summary);
  }

  @override
  Future<void> syncRecoveryKey(Client client) async {
    if (!PlatformInfos.isIOS) return;
    await _state.backgroundPush?.syncRecoveryKeyForClient(client);
  }

  @override
  Future<void> setUpAdditionalPush(Client client) async {
    // The first account after a time with nobody logged in (none listed, or
    // only accounts waiting for their removal): push is set up for it like
    // for a first login.
    if (_state._ensureBackgroundPush()) return;
    if (!PlatformInfos.isIOS) return;
    await _state.backgroundPush?.setupPushForAdditionalClient(client);
  }

  @override
  Future<void> cancelContactSync() => _state.cancelContactsLookup();

  @override
  void reSyncContacts() {
    // The effects of the new active account refresh its contacts; what is left
    // is to remember who owns them, for the wipe at logout.
    final active = _state.clientOrNull;
    if (active != null) _state._rememberContactOwner(active);
  }

  @override
  void markFirstSyncDone() => _state.waitForFirstSync = false;

  @override
  void emit(ClientLoginStateEvent event) {
    // Closed in `dispose`: nobody listens any more, and `add` would throw.
    if (_state.onClientLoginStateChanged.isClosed) return;
    _state.onClientLoginStateChanged.add(event);
  }

  @override
  Future<void> retryPendingRemovals() => Future.wait([
    _state._logoutRemovals.retryAll(),
    _state._candidateRemovals.retryAll(),
  ]);

  @override
  void report(Object error, StackTrace stackTrace, String what) =>
      _state._report(error, stackTrace, 'login: $what');
}
