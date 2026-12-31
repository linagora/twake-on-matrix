import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:async/async.dart' show StreamGroup;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dartz/dartz.dart' hide State;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app_badger/flutter_app_badger.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/data/presence/datasources_impl/matrix_own_presence_source.provider.dart';
import 'package:twake_chat/domain/presence/sources/do_not_disturb_publish_source.dart';
import 'package:twake_chat/data/cached_files/repositories/cached_files_repository.provider.dart';
import 'package:twake_chat/domain/cached_files/repositories/cached_files_repository.dart';
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/domain/app_state/room/create_support_chat_state.dart';
import 'package:twake_chat/domain/usecase/room/create_support_chat_interactor.dart';
import 'package:twake_chat/data/local/localizations/language_cache_manager.dart';
import 'package:twake_chat/data/local/localizations/language_cache_manager.provider.dart';
import 'package:twake_chat/data/repository/user_info_repository.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/user_info/user_info.dart';
import 'package:twake_chat/domain/repository/user_info/user_info_repository.dart';
import 'package:twake_chat/domain/contact/services/contact_sync_service.dart';
import 'package:twake_chat/domain/contact/sources/phonebook_resolver.dart';
import 'package:twake_chat/pages/contacts_tab/providers/contacts_providers.dart';
import 'package:twake_chat/utils/network_connection_service.dart';
import 'package:twake_chat/data/account/client_subscriptions.dart';
import 'package:twake_chat/data/account/login_host.dart';
import 'package:twake_chat/data/account/logout_removals.dart';
import 'package:twake_chat/data/network/interceptor/authorization_interceptor.dart';
import 'package:twake_chat/data/network/interceptor/authorization_interceptor.provider.dart';
import 'package:twake_chat/providers/login_sessions_provider.dart';
import 'package:twake_chat/data/network/interceptor/dynamic_url_interceptor.dart';
import 'package:twake_chat/di/global/network_di.dart';
import 'package:twake_chat/data/hive/hive_collection_tom_database.dart';
import 'package:twake_chat/domain/account/entities/account_boot_snapshot.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/domain/model/homeserver_summary.dart';
import 'package:twake_chat/domain/model/rtc_focus.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/domain/model/tom_configurations.dart';
import 'package:twake_chat/domain/exception/tom_configuration_not_found.dart';
import 'package:twake_chat/domain/model/tom_server_information.dart';
import 'package:twake_chat/domain/repository/tom_configurations_repository.dart';
import 'package:twake_chat/providers/account_services_providers.dart';
import 'package:twake_chat/providers/account_switch_coordinator.dart';
import 'package:twake_chat/providers/account_switch_effects_provider.dart';
import 'package:twake_chat/presentation/model/client_login_state_event.dart';
import 'package:twake_chat/providers/push_removals_controller.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';
import 'package:twake_chat/providers/account_boot_snapshot_provider.dart';
import 'package:twake_chat/data/account/repositories/account_repository_impl.provider.dart';
import 'package:twake_chat/data/account/datasources_impl/client_manager_account_data_source.provider.dart';
import 'package:twake_chat/providers/boot_clients_provider.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/data/account/sources/account_client_registry.provider.dart';
import 'package:twake_chat/providers/accounts_provider.dart';
import 'package:twake_chat/data/model/federation_server/federation_configuration.dart';
import 'package:twake_chat/domain/account/entities/account_id.dart';
import 'package:twake_chat/domain/account/entities/accounts_state.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/domain/repository/federation_configurations_repository.dart';
import 'package:twake_chat/data/repository/federation_configurations_repository_impl.provider.dart';
import 'package:twake_chat/data/repository/tom_configurations_repository_impl.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/set_active_client_state.dart';

import '../data/account/fakes.dart';

/// The channels `MatrixState` talks to on a macOS host: notifications, window
/// lifecycle and Dock badge.
const _macosChannels = [
  'dexterous.com/flutter/local_notifications',
  'app.twake/lifecycle',
  'g123k/flutter_app_badger',
];

/// Remembers that something listened to its stream.
class _WatchedController<T> extends CachedStreamController<T> {
  bool listened = false;

  @override
  Stream<T> get stream {
    listened = true;
    return super.stream;
  }
}

/// Tells whether something still listens to its stream.
class _ListenedController<T> extends CachedStreamController<T> {
  final _controller = StreamController<T>.broadcast();

  bool get hasListener => _controller.hasListener;

  @override
  Stream<T> get stream => _controller.stream;

  @override
  void add(T value) => _controller.add(value);
}

class _CountingToMDatabase implements HiveCollectionToMDatabase {
  int clears = 0;

  @override
  Future<void> clear() async => clears++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A client with the streams and the http client `MatrixState` opens at boot.
class _BootClient extends FakeAccountClient {
  _BootClient(super.clientName, {super.userID});

  final _onRoomKeyRequest = CachedStreamController<RoomKeyRequest>();
  final _onKeyVerificationRequest = CachedStreamController<KeyVerification>();
  final _onLoginStateChanged = _WatchedController<LoginState>();
  final _onUiaRequest = CachedStreamController<UiaRequest>();
  final _onSyncStatus = _ListenedController<SyncStatusUpdate>();
  final _onToDeviceEvent = CachedStreamController<ToDeviceEvent>();
  final _onSync = CachedStreamController<SyncUpdate>();
  final _onSessionCleared = CachedStreamController<SessionClearReason>();
  final _onAccountData = CachedStreamController<BasicEvent>();
  final _httpClient = http.Client();

  @override
  CachedStreamController<SessionClearReason> get onSessionCleared =>
      _onSessionCleared;

  @override
  CachedStreamController<BasicEvent> get onAccountData => _onAccountData;

  @override
  Future<void>? get accountDataLoading => Future.value();

  @override
  DateTime? get accessTokenExpiresAt => null;

  @override
  set backgroundSync(bool _) {}

  @override
  set syncPresence(PresenceType? _) {}

  @override
  CachedStreamController<SyncUpdate> get onSync => _onSync;

  /// The Dock badge counts the rooms of every client.
  @override
  List<Room> get rooms => const [];

  @override
  CachedStreamController<RoomKeyRequest> get onRoomKeyRequest =>
      _onRoomKeyRequest;

  @override
  CachedStreamController<KeyVerification> get onKeyVerificationRequest =>
      _onKeyVerificationRequest;

  @override
  _WatchedController<LoginState> get onLoginStateChanged =>
      _onLoginStateChanged;

  @override
  CachedStreamController<UiaRequest> get onUiaRequest => _onUiaRequest;

  @override
  _ListenedController<SyncStatusUpdate> get onSyncStatus => _onSyncStatus;

  @override
  CachedStreamController<ToDeviceEvent> get onToDeviceEvent => _onToDeviceEvent;

  @override
  http.Client get httpClient => _httpClient;

  /// A client that has not synced yet. The real getter is a stored batch; the
  /// fake would throw, and on Linux that throw escapes the unawaited
  /// registration.
  @override
  String? get prevBatch => null;
}

/// A client with rooms in its list, all under the default push rules.
class _RoomsBootClient extends _BootClient {
  _RoomsBootClient(super.clientName, {super.userID});

  @override
  List<Room> rooms = const [];

  @override
  PushRuleSet? get globalPushRules => null;
}

/// A client whose subscriptions cannot be registered.
class _BrokenBootClient extends _BootClient {
  _BrokenBootClient(super.clientName, {super.userID});

  @override
  CachedStreamController<RoomKeyRequest> get onRoomKeyRequest =>
      throw StateError('broken client');
}

/// A client with an access token and no homeserver, which is all the ToM
/// set-up of a switch reads.
class _ToMClient extends _BootClient {
  _ToMClient(super.clientName, {super.userID, this.server});

  /// The homeserver of the account; none by default, which skips the
  /// discovery of the switch.
  final Uri? server;

  @override
  String? get accessToken => 'token-$clientName';

  @override
  Uri? get homeserver => server;
}

/// Stores a ToM configuration for the accounts it was given and, like the real
/// repository, throws for any other.
/// A client whose access token expires; [refreshToken] is the one its
/// database holds.
class _ExpiringClient extends _BootClient {
  _ExpiringClient(super.clientName, {super.userID});

  @override
  String? accessToken = 'old';
}

class _FakeToMConfigurationsRepository extends Fake
    implements ToMConfigurationsRepository {
  _FakeToMConfigurationsRepository(this.stored);

  final Map<String, ToMConfigurations> stored;
  final saved = <String, ToMConfigurations>{};

  @override
  Future<ToMConfigurations> getTomConfigurations(String userId) async =>
      stored[userId] ?? (throw ToMConfigurationNotFound());

  @override
  Future<void> saveTomConfigurations(
    String userId,
    ToMConfigurations toMConfigurations,
  ) async => saved[userId] = toMConfigurations;
}

/// Like [_FakeToMConfigurationsRepository], but once its [hold] is armed, the
/// [heldRead]-th read of [gatedId] (the second by default) waits for it and
/// then returns [lateValue], or finds nothing when there is none: the fallback
/// read of a switch that a newer one supersedes meanwhile.
class _GatedToMConfigurationsRepository
    extends _FakeToMConfigurationsRepository {
  _GatedToMConfigurationsRepository(
    super.stored, {
    required this.gatedId,
    this.lateValue,
    this.heldRead = 2,
  });

  final String gatedId;
  final ToMConfigurations? lateValue;
  final int heldRead;
  final hold = _Hold();
  int _reads = 0;

  @override
  Future<ToMConfigurations> getTomConfigurations(String userId) async {
    if (!hold.armed || userId != gatedId || ++_reads < heldRead) {
      return super.getTomConfigurations(userId);
    }
    await hold.pass();
    return lateValue ?? (throw ToMConfigurationNotFound());
  }
}

/// Like [_FakeToMConfigurationsRepository], but runs [onRead] with its
/// number before answering each read of [userId].
class _HookedToMConfigurationsRepository
    extends _FakeToMConfigurationsRepository {
  _HookedToMConfigurationsRepository(
    super.stored, {
    required this.userId,
    required this.onRead,
  });

  final String userId;
  final void Function(int read) onRead;
  int _reads = 0;

  @override
  Future<ToMConfigurations> getTomConfigurations(String userId) async {
    if (userId == this.userId) onRead(++_reads);
    return super.getTomConfigurations(userId);
  }
}

/// Holds the read that reaches it once [armed], until [gate] completes.
class _Hold {
  // Sync: the test body creates them outside the real async zone it awaits in.
  final gate = Completer<void>.sync();
  final reached = Completer<void>.sync();
  bool armed = false;

  Future<void> pass() {
    reached.complete();
    return gate.future;
  }
}

/// Records the accounts it looks the support chat up for, and finds the room
/// `!support-<account>`.
class _RecordingSupportChat extends Fake
    implements CreateSupportChatInteractor {
  final lookedUp = <String>[];

  @override
  Stream<Either<Failure, Success>> execute(
    Client client, {
    DiscoveryInformation? cachedDiscovery,
  }) async* {
    lookedUp.add(client.clientName);
    yield Right(SupportChatExisted(roomId: '!support-${client.clientName}'));
  }
}

/// The server language of each account.
class _FakeUserInfoRepository extends Fake implements UserInfoRepository {
  _FakeUserInfoRepository(this.languages);

  final Map<String, String?> languages;
  bool fails = false;
  final refreshes = <String>[];

  final lookups = <String>[];

  Completer<void>? firstRefreshHold;
  Completer<void>? firstLookupHold;

  @override
  Future<UserInfo> getUserInfo(String userId, {bool refresh = false}) async {
    final id = Uri.decodeComponent(userId);
    (refresh ? refreshes : lookups).add(id);
    if (fails) throw Exception('offline');
    final language = languages[id];
    if (refresh && refreshes.length == 1) await firstRefreshHold?.future;
    if (!refresh && lookups.length == 1) await firstLookupHold?.future;
    return UserInfo(language: language);
  }
}

/// Once its [hold] is armed, the first read of the stored language waits for
/// it.
class _GatedLanguageCacheManager extends Fake implements LanguageCacheManager {
  final hold = _Hold();
  final shared = <String, String>{};
  Locale? stored;
  bool writeFails = false;
  bool readFails = false;

  @override
  Future<void> removeLanguage() async => stored = null;

  @override
  Future<void> persistSharedLanguage(String userId, String? language) async {
    if (writeFails) throw Exception('disk full');
    language == null ? shared.remove(userId) : shared[userId] = language;
  }

  @override
  Future<String?> getSharedLanguage(String userId) async {
    if (readFails) throw Exception('disk unreadable');
    return shared[userId];
  }

  @override
  Future<Locale?> getStoredLanguage() async {
    if (hold.armed && !hold.reached.isCompleted) await hold.pass();
    return stored;
  }
}

/// The switch effects with only the ToM set-up of `MatrixState`: it is the one
/// step under test and the others need the whole app wiring.
class _ToMOnlyEffects implements AccountSwitchEffects {
  _ToMOnlyEffects(this.matrix);

  final MatrixState matrix;

  // Sync: an extra await would reorder the switches these effects overtake.
  @override
  Future<void> loadCachedHomeserverInfo(Client client, SwitchToken token) =>
      SynchronousFuture(null);

  @override
  Future<void> setUpToM(Client client, SwitchToken token) =>
      matrix.setUpToM(client, token);

  @override
  void createVoipPlugin() {}

  @override
  Future<void> persistActiveAccount(Client client, SwitchToken token) async {}

  @override
  Future<void> loadUserInfo(Client client, SwitchToken token) async {}

  @override
  Future<void> loadHomeserverInfo(Client client, SwitchToken token) async {}

  @override
  void refreshContacts(Client client) {}

  @override
  void createSupportChat(Client client) {}

  @override
  void configureSentryUser(Client client) {}
}

/// The switch effects with only the user info step of `MatrixState`.
class _UserInfoOnlyEffects extends _ToMOnlyEffects {
  _UserInfoOnlyEffects(super.matrix);

  @override
  Future<void> setUpToM(Client client, SwitchToken token) async {}

  @override
  Future<void> loadUserInfo(Client client, SwitchToken token) =>
      matrix.loadUserInfo(client, token);
}

/// The switch effects that note the video call url the app holds when the
/// user info, the first network step, starts.
class _NoopContactSync extends Fake implements ContactSyncService {
  int refreshes = 0;

  @override
  Future<void> refresh({bool resolvePhonebook = false}) async => refreshes++;
}

/// The ToM set-up of a switch, then the read of its homeserver.
class _ToMAndHomeserverEffects extends _ToMOnlyEffects {
  _ToMAndHomeserverEffects(super.matrix);

  @override
  Future<void> loadHomeserverInfo(Client client, SwitchToken token) =>
      matrix.loadHomeserverInfo(client, token);
}

class _DiscoveryEffects extends _ToMOnlyEffects {
  _DiscoveryEffects(super.matrix);

  String? videoCallUrlAtUserInfo;

  @override
  Future<void> loadCachedHomeserverInfo(Client client, SwitchToken token) =>
      matrix.loadCachedHomeserverInfo(client, token);

  @override
  Future<void> setUpToM(Client client, SwitchToken token) async {}

  @override
  Future<void> loadUserInfo(Client client, SwitchToken token) async =>
      videoCallUrlAtUserInfo = matrix.loginHomeserverSummary?.videoCallBaseUrl;
}

/// A database that holds the well-known [cached] on a previous run.
class _WellKnownDatabase extends Fake implements DatabaseApi {
  _WellKnownDatabase(this.cached);

  final Map<String, Object?> cached;

  @override
  Future<({Map<String, Object?> content, DateTime savedAt})?>
  getCustomCacheObject(String cacheKey) async => cacheKey == 'well_known'
      ? (content: cached, savedAt: DateTime.now())
      : null;
}

/// A client whose database holds the well-known it cached on a previous run.
class _CachedDiscoveryClient extends _ToMClient {
  _CachedDiscoveryClient(
    super.clientName, {
    super.userID,
    super.server,
    required Map<String, Object?> wellKnown,
  }) : database = _WellKnownDatabase(wellKnown);

  @override
  final DatabaseApi database;
}

/// The switch effects with no step of `MatrixState`: records the accounts
/// they were applied to.
class _RecordingEffects extends _ToMOnlyEffects {
  _RecordingEffects(super.matrix);

  final applied = <String>[];

  @override
  Future<void> setUpToM(Client client, SwitchToken token) async =>
      applied.add(client.clientName);
}

/// The switch effects with only the homeserver step of `MatrixState`.
class _HomeserverOnlyEffects extends _ToMOnlyEffects {
  _HomeserverOnlyEffects(super.matrix);

  @override
  Future<void> setUpToM(Client client, SwitchToken token) async {}

  @override
  Future<void> loadHomeserverInfo(Client client, SwitchToken token) =>
      matrix.loadHomeserverInfo(client, token);
}

/// The switch effects whose ToM step, once [hold] is armed, persists the
/// account of `b` only after it was held: with the token of a switch that was
/// overtaken by then. The persist step of the others is the one of
/// `MatrixState`.
class _PersistingEffects extends _ToMOnlyEffects {
  _PersistingEffects(super.matrix, this.hold);

  final _Hold hold;

  @override
  Future<void> setUpToM(Client client, SwitchToken token) async {
    if (client.clientName != 'b' || !hold.armed) return;
    await hold.pass();
    await matrix.persistActiveAccount(client, token);
  }

  @override
  Future<void> persistActiveAccount(Client client, SwitchToken token) =>
      matrix.persistActiveAccount(client, token);
}

/// A client whose well-known names its own homeserver. Once [useNetwork] is
/// called it is not logged in, so the well-known is read from [httpClient]
/// and not from the database, and that read waits for [hold] once armed.
class _WellKnownClient extends _BootClient {
  _WellKnownClient(super.clientName, {super.userID, this.hold});

  final _Hold? hold;
  Uri? _homeserver;
  bool _logged = true;

  late final _answering = MockClient((request) async {
    final held = hold;
    if (held != null && held.armed && !held.reached.isCompleted) {
      await held.pass();
    }
    return http.Response(
      jsonEncode({
        'm.homeserver': {'base_url': 'https://hs.$clientName'},
      }),
      200,
    );
  });

  /// Gives the client its homeserver, as a boot that found one would have.
  void announce() => _homeserver = _announcedBy(clientName);

  @override
  Uri? get homeserver => _homeserver;

  @override
  set homeserver(Uri? value) => _homeserver = value;

  void useNetwork() => _logged = false;

  @override
  bool isLogged() => _logged;

  @override
  http.Client get httpClient => _answering;
}

/// The homeserver that [_WellKnownClient] `name` announces.
Uri _announcedBy(String name) => Uri.parse('https://hs.$name');

/// Registers the interceptors the ToM set-up writes and [repository]; returns
/// the ToM server interceptor.
DynamicUrlInterceptors _registerToM(
  ToMConfigurationsRepository repository, {
  AuthorizationInterceptor? authorization,
}) {
  final tomServer = DynamicUrlInterceptors();
  getIt
    ..registerSingleton<DynamicUrlInterceptors>(
      tomServer,
      instanceName: NetworkDI.tomServerUrlInterceptorName,
    )
    ..registerSingleton<DynamicUrlInterceptors>(
      DynamicUrlInterceptors(),
      instanceName: NetworkDI.homeServerUrlInterceptorName,
    )
    ..registerSingleton<DynamicUrlInterceptors>(
      DynamicUrlInterceptors(),
      instanceName: NetworkDI.identityServerUrlInterceptorName,
    )
    ..registerSingleton<AuthorizationInterceptor>(
      authorization ?? AuthorizationInterceptor(),
    )
    ..registerSingleton<ToMConfigurationsRepository>(repository);
  return tomServer;
}

/// The ToM repository [_registerToM] put in GetIt, for the provider that now
/// builds it natively.
final _tomFromGetIt = tomConfigurationsRepositoryProvider.overrideWith(
  (ref) => getIt.get<ToMConfigurationsRepository>(),
);

ToMConfigurations _toM(String url) => ToMConfigurations(
  tomServerInformation: ToMServerInformation(baseUrl: Uri.parse(url)),
);

String _languageCode() => LocalizationService.currentLocale.value.languageCode;

List<Override> _languageOverrides(
  UserInfoRepository userInfo,
  LanguageCacheManager languages,
) => [
  userInfoRepositoryProvider.overrideWithValue(userInfo),
  languageCacheManagerProvider.overrideWithValue(languages),
];

/// A service of the app wiring that these tests do not register, read
/// directly or through a provider that failed on it.
bool _isMissingWiring(Object error) {
  Object current = error;
  while (current is ProviderException) {
    current = current.exception;
  }
  return current is StateError &&
      current.message.contains('is not registered inside GetIt');
}

/// Waits, in real time, until [done] holds.
Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// A file opened in an encrypted room, one in a clear room, and a file of
/// another library, in the directory that path_provider returns.
({List<File> downloads, File other}) _downloadedFiles() {
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final tempDir = Directory.systemTemp.createTempSync('logout_downloads');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (_) async => tempDir.path);
  addTearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });
  final downloads = [
    File(p.join(tempDir.path, 'decrypted', r'$e1:s', 'Secret.pdf')),
    File(p.join(tempDir.path, r'$e2:s', 'Plain.pdf')),
  ];
  final other = File(p.join(tempDir.path, 'flutter_callback_cache.json'));
  for (final file in [...downloads, other]) {
    file.createSync(recursive: true);
  }
  return (downloads: downloads, other: other);
}

Future<void> _logoutAndWait(
  _Harness harness,
  _BootClient loggedOut,
  bool Function() complete,
) async {
  loggedOut.onLoginStateChanged.add(LoginState.loggedOut);
  await _pumpUntil(harness, complete);
}

/// The last logout waits for frames.
Future<void> _pumpUntil(
  _Harness harness,
  bool Function() done, {
  Duration frame = Duration.zero,
}) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await harness.tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await harness.tester.pump(frame);
  }
}

/// The active account `a` and the one that replaces it, with the contacts
/// lookup stopped. A logout and a rolled-back login both hand over this way.
({_BootClient active, _BootClient next, _Harness harness}) _activeAndNext(
  WidgetTester tester,
) {
  final active = _BootClient('a', userID: '@a:s');
  final next = _BootClient('b', userID: '@b:s');
  return (
    active: active,
    next: next,
    harness: _handoverHarness(tester, [active, next]),
  );
}

/// Accounts with the contacts lookup stopped, the way a logout and a
/// rolled-back login both hand the active account over.
_Harness _handoverHarness(
  WidgetTester tester,
  List<Client> clients, {
  ReportFailure? report,
  LanguageCacheManager? languages,
}) => _Harness(
  tester,
  clients,
  overrides: [
    phonebookResolverProvider.overrideWithValue(_NoopPhonebookResolver()),
    if (report != null) reportFailureProvider.overrideWithValue(report),
    if (languages != null)
      languageCacheManagerProvider.overrideWithValue(languages),
  ],
);

Future<({AccountSwitchCoordinator coordinator, _RecordingEffects effects})>
_recordedSwitch(_Harness harness, {bool gated = false}) async {
  late _RecordingEffects effects;
  final coordinator = await harness.switchingWith(
    (matrix) => effects = _RecordingEffects(matrix),
    routed: true,
    gated: gated,
  );
  return (coordinator: coordinator, effects: effects);
}

void _expectActive(
  _Harness harness,
  Client next,
  _RecordingEffects effects,
  String name,
) {
  expect(harness.container.read(activeMatrixClientProvider), same(next));
  expect(harness.container.read(accountClientsProvider), [next]);
  expect(effects.applied, [name]);
}

/// A screen behind login: it watches the active client.
class _ClientReader extends ConsumerStatefulWidget {
  const _ClientReader({required this.onDispose});

  final VoidCallback onDispose;

  @override
  ConsumerState<_ClientReader> createState() => _ClientReaderState();
}

class _ClientReaderState extends ConsumerState<_ClientReader> {
  @override
  Widget build(BuildContext context) {
    ref.watch(matrixClientProvider);
    return const SizedBox();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }
}

/// `setActiveClient` stops the contacts lookup of the account being left.
class _NoopPhonebookResolver extends Fake implements PhonebookResolver {
  @override
  Future<void> cancel() async {}
}

class _HeldContactSync extends Fake implements ContactSyncService {
  _HeldContactSync(this.held);

  final Completer<void> held;
  bool clearing = false;

  @override
  Future<void> clear() {
    clearing = true;
    return held.future;
  }

  @override
  Future<void> refresh({bool resolvePhonebook = false}) async {}
}

// The launch sweep runs in an isolate, which a widget test never lets finish.
class _RecordingCachedFiles implements CachedFilesRepository {
  _RecordingCachedFiles({this.error});

  final Object? error;
  int calls = 0;

  @override
  Future<void> deleteFilesCachedBefore(DateTime cutoff) async {
    calls++;
    if (error case final error?) throw error;
  }
}

class _RecordingOwnPresence {
  final published = <String>[];

  _OwnPresenceOf of(Client client) => _OwnPresenceOf(this, client);
}

class _OwnPresenceOf implements DoNotDisturbPublishSource {
  _OwnPresenceOf(this._recorder, this._client);

  final _RecordingOwnPresence _recorder;
  final Client _client;

  @override
  Stream<void> watchDoNotDisturbRule() => StreamGroup.merge([
    Stream.value(null),
    _client.onAccountData.stream.where(
      (event) => event.type == EventTypes.PushRules,
    ),
  ]);

  @override
  Future<void> publishDoNotDisturb() async =>
      _recorder.published.add(_client.clientName);
}

/// Mounts `Matrix` over a container that `main` would have built: the boot
/// clients and the persisted state are overridden.
class _Harness {
  _Harness(
    WidgetTester tester,
    List<Client> clients, {
    AccountBootSnapshot snapshot = const AccountBootSnapshot(),
    List<Override> overrides = const [],
    bool disposeContainer = true,
    bool tomFromGetIt = true,
    CachedFilesRepository? cachedFiles,
    FakeAccountClientDataSource? accountClientDataSource,
    _RecordingOwnPresence? ownPresence,
  }) : this._(
         tester,
         clients,
         ownPresence ?? _RecordingOwnPresence(),
         snapshot: snapshot,
         overrides: overrides,
         disposeContainer: disposeContainer,
         tomFromGetIt: tomFromGetIt,
         cachedFiles: cachedFiles,
         accountClientDataSource: accountClientDataSource,
       );

  _Harness._(
    this.tester,
    this.clients,
    this.ownPresence, {
    required AccountBootSnapshot snapshot,
    required List<Override> overrides,
    required bool disposeContainer,
    required bool tomFromGetIt,
    required CachedFilesRepository? cachedFiles,
    required FakeAccountClientDataSource? accountClientDataSource,
  }) : container = ProviderContainer(
         retry: (_, _) => null,
         overrides: [
           if (tomFromGetIt) _tomFromGetIt,
           accountClientDataSourceProvider.overrideWithValue(
             accountClientDataSource ?? FakeAccountClientDataSource(),
           ),
           bootClientsProvider.overrideWithValue(clients),
           bootAccountSnapshotProvider.overrideWithValue(snapshot),
           cachedFilesRepositoryProvider.overrideWithValue(
             cachedFiles ?? _RecordingCachedFiles(),
           ),
           doNotDisturbPublishSourceProvider.overrideWith(
             (ref, client) => ownPresence.of(client),
           ),
           ...overrides,
         ],
       ) {
    if (disposeContainer) addTearDown(container.dispose);
  }

  final WidgetTester tester;
  final List<Client> clients;
  final ProviderContainer container;
  final _RecordingOwnPresence ownPresence;

  MatrixState get matrix => tester.state<MatrixState>(find.byType(Matrix));

  /// The post-frame `initMatrix` needs the whole app wiring, which these tests
  /// do not cover: the services it reads from GetIt are missing, and only
  /// those failures are dropped. Any other error, of [body] or of the boot,
  /// fails the test.
  Future<void> run(Future<void> Function() body) async {
    final done = Completer<void>();
    final unexpected = <Object>[];
    // On a macOS host `MatrixState` builds the macOS notifications port, and
    // the plugin reads the target platform, which `flutter test` sets to
    // Android: it is set to macOS, with the plugin channels answered.
    final onMacOS = Platform.isMacOS;
    if (onMacOS) {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      for (final name in _macosChannels) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(MethodChannel(name), (_) async => true);
      }
    }
    runZonedGuarded(
      () async {
        try {
          await body();
          done.complete();
        } catch (e, s) {
          done.completeError(e, s);
        }
      },
      (e, s) {
        if (!_isMissingWiring(e)) unexpected.add(e);
      },
    );
    try {
      await done.future;
    } finally {
      if (onMacOS) {
        debugDefaultTargetPlatformOverride = null;
        for (final name in _macosChannels) {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(MethodChannel(name), null);
        }
      }
    }
    expect(unexpected, isEmpty, reason: 'errors outside of the app wiring');
  }

  /// [routed]: the app navigator and the translations are there, for the
  /// snack bars a logout shows.
  /// [gated]: as under the force-update gate, which replaces the page of the
  /// app: the translations are there, the navigator of the app is not.
  Future<void> mount({bool routed = false, bool gated = false}) {
    if (routed) {
      TwakeApp.routerKey = GlobalKey<NavigatorState>();
      getIt.registerSingleton(ResponsiveUtils());
    }
    return tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorKey: routed && !gated ? TwakeApp.routerKey : null,
          localizationsDelegates: routed ? L10n.localizationsDelegates : null,
          supportedLocales: routed
              ? L10n.supportedLocales
              : const [Locale('en', 'US')],
          home: Matrix(
            child: routed ? const Scaffold(body: SizedBox()) : const SizedBox(),
          ),
        ),
      ),
    );
  }

  Future<void> unmount() async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SizedBox()),
    );
    await tester.pump();
  }

  /// Mounts, lets the boot run, then makes [effects] the switch effects.
  Future<AccountSwitchCoordinator> switchingWith(
    AccountSwitchEffects Function(MatrixState matrix) effects, {
    bool routed = false,
    bool gated = false,
  }) async {
    await mount(routed: routed, gated: gated);
    await settle();
    container
        .read(accountSwitchEffectsHolderProvider.notifier)
        .set(effects(matrix));
    return container.read(accountSwitchCoordinatorProvider);
  }

  /// Lets the real async work of `initMatrix` and of the handlers run.
  Future<void> settle() =>
      tester.runAsync(() => Future<void>.delayed(Duration.zero));
}

/// A switch from `a` to `b` that [hold] catches in its ToM set-up and that a
/// switch to `c` overtakes before [hold] lets it go.
class _ToMOvertaking {
  _ToMOvertaking(WidgetTester tester, this.hold)
    : harness = _toMHarness(tester);

  final _Harness harness;
  final _Hold hold;

  /// Runs it; [whenOvertaken] runs once the switch to `c` is done. Returns
  /// whether the switch to `b` applied.
  Future<bool?> run({void Function()? whenOvertaken}) async {
    bool? applied;
    await harness.run(() async {
      final coordinator = await harness.switchingWith(_ToMOnlyEffects.new);

      await harness.tester.runAsync(() async {
        hold.armed = true;
        final superseded = coordinator.apply(harness.clients[1]);
        await hold.reached.future;
        await coordinator.apply(harness.clients[2]);
        whenOvertaken?.call();
        hold.gate.complete();
        applied = await superseded;
      });
    });
    return applied;
  }
}

/// Accounts `a`, `b` and `c` with a ToM token. The login configuration
/// persister, which the fresh-install fallback saves through, can be built:
/// its federation repository is a fake, not the GetIt one.
_Harness _toMHarness(WidgetTester tester, {Uri? serverOfB}) => _Harness(
  tester,
  [
    _ToMClient('a', userID: '@a:s'),
    _ToMClient('b', userID: '@b:s', server: serverOfB),
    _ToMClient('c', userID: '@c:s'),
  ],
  overrides: [
    federationConfigurationsRepositoryProvider.overrideWithValue(
      _RecordingFederation(),
    ),
    phonebookResolverProvider.overrideWithValue(_NoopPhonebookResolver()),
  ],
);

/// A homeserver summary that announces a federation server.
HomeserverSummary _summaryWithFederation() => HomeserverSummary(
  discoveryInformation: DiscoveryInformation(
    mHomeserver: HomeserverInformation(baseUrl: Uri.parse('https://a')),
    additionalProperties: {
      'm.federated_identity_services': {
        'base_urls': ['https://fed.example'],
      },
    },
  ),
  versions: GetVersionsResponse(versions: []),
  loginFlows: [],
);

class _RecordingFederation extends Fake
    implements FederationConfigurationsRepository {
  final saved = <String>[];

  @override
  Future<void> saveFederationConfigurations(
    String userId,
    FederationConfigurations configurations,
  ) async => saved.add(userId);
}

class _UnusedTom extends Fake implements ToMConfigurationsRepository {}

/// A homeserver summary that announces the ToM server at [url].
HomeserverSummary _summaryWithToM(
  String url, {
  String homeserver = 'https://c',
  String? ssoIssuer,
}) => HomeserverSummary(
  discoveryInformation: DiscoveryInformation(
    mHomeserver: HomeserverInformation(baseUrl: Uri.parse(homeserver)),
    additionalProperties: {
      ToMServerInformation.tomServerKey: {'base_url': url, 'server_name': 'c'},
      if (ssoIssuer != null) 'm.authentication': {'issuer': ssoIssuer},
    },
  ),
  versions: GetVersionsResponse(versions: []),
  loginFlows: [],
);

class _FakeNetworkConnectionService extends Fake
    implements NetworkConnectionService {
  @override
  Stream<ConnectivityResult> getStreamInstance() => const Stream.empty();
}

class _CountingRemovals extends LogoutRemovals {
  int disposes = 0;
  int retryAlls = 0;

  @override
  Future<void> retryAll() {
    retryAlls++;
    return super.retryAll();
  }

  @override
  void dispose() {
    disposes++;
    super.dispose();
  }
}

class _CountingSubscriptions extends ClientSubscriptions {
  int cancelAlls = 0;

  @override
  Future<void> cancelAll() {
    cancelAlls++;
    return super.cancelAll();
  }
}

HomeserverSummary _summaryWithoutToM(String homeserver) => HomeserverSummary(
  discoveryInformation: DiscoveryInformation(
    mHomeserver: HomeserverInformation(baseUrl: Uri.parse(homeserver)),
  ),
  versions: GetVersionsResponse(versions: []),
  loginFlows: [],
);

HomeserverSummary _loginSummaryWith(String issuer) => HomeserverSummary(
  discoveryInformation: DiscoveryInformation(
    mHomeserver: HomeserverInformation(
      baseUrl: Uri.parse('https://hs.example.com'),
    ),
    additionalProperties: {
      ToMServerInformation.tomServerKey: {
        'base_url': 'https://tom.example.com',
        'server_name': 'example.com',
      },
      'm.authentication': {'issuer': issuer},
    },
  ),
  versions: GetVersionsResponse(versions: ['r1.6.0']),
  loginFlows: [],
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    getIt.registerSingleton<NetworkConnectionService>(
      _FakeNetworkConnectionService(),
    );
  });
  tearDown(getIt.reset);

  testWidgets('the account services are freed once, by the container', (
    tester,
  ) async {
    final logout = _CountingRemovals();
    final push = _CountingRemovals();
    final candidate = _CountingRemovals();
    final subscriptions = _CountingSubscriptions();
    final harness = _Harness(
      tester,
      [_BootClient('a', userID: '@a:s')],
      disposeContainer: false,
      overrides: [
        clientSubscriptionsProvider.overrideWith((ref) {
          ref.onDispose(() => unawaited(subscriptions.cancelAll()));
          return subscriptions;
        }),
        logoutRemovalsProvider.overrideWith((ref) {
          ref.onDispose(logout.dispose);
          return logout;
        }),
        pushRemovalsProvider.overrideWith((ref) {
          ref.onDispose(push.dispose);
          return push;
        }),
        candidateRemovalsProvider.overrideWith((ref) {
          ref.onDispose(candidate.dispose);
          return candidate;
        }),
      ],
    );

    await harness.run(() async {
      await harness.mount();
      await harness.unmount();
    });

    expect(subscriptions.cancelAlls, 1);
    expect(logout.disposes, 0);
    expect(push.disposes, 0);
    expect(candidate.disposes, 0);

    harness.container.dispose();

    expect(subscriptions.cancelAlls, 2);
    expect(logout.disposes, 1);
    expect(push.disposes, 1);
    expect(candidate.disposes, 1);
  });

  testWidgets('a sync status after the unmount does not reach MatrixState', (
    tester,
  ) async {
    final client = _BootClient('a', userID: '@a:s');
    final harness = _Harness(tester, [client]);

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
      expect(client.onSyncStatus.hasListener, isTrue);
      await harness.unmount();

      client.onSyncStatus.add(const SyncStatusUpdate(SyncStatus.finished));
      await harness.settle();
    });

    expect(client.onSyncStatus.hasListener, isFalse);
  });

  testWidgets('a cancel that fails at the unmount is reported, not thrown', (
    tester,
  ) async {
    final reports = <String>[];
    final subscriptions = ClientSubscriptions()
      ..open('a')
      ..keep(
        'a',
        'broken',
        () =>
            () async => throw StateError('cancel failed'),
      );
    final harness = _Harness(
      tester,
      [_BootClient('a', userID: '@a:s')],
      overrides: [
        clientSubscriptionsProvider.overrideWithValue(subscriptions),
        reportFailureProvider.overrideWithValue(
          (error, stackTrace, what) => reports.add(what),
        ),
      ],
    );

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
      await harness.unmount();
      await harness.settle();
    });

    expect(reports, ['MatrixState: subscriptions at dispose']);
  });

  testWidgets('a MatrixState mounted again on the same container listens to '
      'its clients again', (tester) async {
    final client = _BootClient('a', userID: '@a:s');
    final harness = _Harness(tester, [client]);

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
      await harness.unmount();
      client.onLoginStateChanged.listened = false;

      await harness.mount();
      await harness.settle();
    });

    expect(client.onLoginStateChanged.listened, isTrue);
  });

  testWidgets('the set-up of a login saves the authentication server of the '
      'summary it is given and the type of the login', (tester) async {
    final repository = _FakeToMConfigurationsRepository({});
    _registerToM(repository);
    final client = _ToMClient('a', userID: '@a:s');
    final harness = _Harness(
      tester,
      [client],
      overrides: [
        federationConfigurationsRepositoryProvider.overrideWithValue(
          _RecordingFederation(),
        ),
      ],
    );

    await harness.run(() async {
      await harness.mount();
      harness.container
          .read(loginHomeserverSummaryProvider.notifier)
          .set(_loginSummaryWith('https://auth.picked'));
      await harness.matrix.setUpToMServicesInLogin(
        client,
        _loginSummaryWith('https://auth.of-the-login'),
        LoginType.mLoginToken,
      );
    });

    expect(repository.saved['@a:s']?.authUrl, 'https://auth.of-the-login');
    expect(repository.saved['@a:s']?.loginType, LoginType.mLoginToken);
  });

  testWidgets('a login without its own summary saves no ToM configuration '
      'of the active account', (tester) async {
    final repository = _FakeToMConfigurationsRepository({});
    _registerToM(repository);
    final client = _ToMClient('a', userID: '@a:s');
    final harness = _Harness(
      tester,
      [client],
      overrides: [
        federationConfigurationsRepositoryProvider.overrideWithValue(
          _RecordingFederation(),
        ),
      ],
    );

    await harness.run(() async {
      await harness.mount();
      harness.container
          .read(loginHomeserverSummaryProvider.notifier)
          .set(_loginSummaryWith('https://auth.active'));
      await harness.matrix.setUpToMServicesInLogin(client);
    });

    expect(repository.saved, isEmpty);
  });

  testWidgets('MatrixState starts on the boot accounts that main overrode', (
    tester,
  ) async {
    final client = _BootClient('a', userID: '@a:s');
    final harness = _Harness(tester, [client]);

    Client? active;
    List<Client>? listed;
    await harness.run(() async {
      await harness.mount();
      active = harness.container.read(activeMatrixClientProvider);
      listed = harness.container.read(accountClientsProvider);
    });

    // The state adopts the boot clients at its first read, whichever
    // provider is read first.
    expect(active, same(client));
    expect(listed, [client]);
  });

  testWidgets('setActiveClient tells an account that waits for its removal '
      'from an unknown one', (tester) async {
    final active = _BootClient('a', userID: '@a:s');
    final waiting = _BootClient('b', userID: '@b:s');
    final harness = _Harness(
      tester,
      [active, waiting],
      snapshot: const AccountBootSnapshot(pendingRemovalIds: {'b'}),
      overrides: [
        phonebookResolverProvider.overrideWithValue(_NoopPhonebookResolver()),
      ],
    );

    SetActiveClientState? known;
    SetActiveClientState? unknown;
    await harness.run(() async {
      await harness.mount();
      final matrix = harness.matrix;
      known = await tester.runAsync(() => matrix.setActiveClient(waiting));
      unknown = await tester.runAsync(
        () => matrix.setActiveClient(_BootClient('x', userID: '@x:s')),
      );
    });

    expect(known, SetActiveClientState.unavailable);
    expect(unknown, SetActiveClientState.unknownClient);
  });

  testWidgets('a new session of an account drops its kept pusher deletion', (
    tester,
  ) async {
    final client = _BootClient('a', userID: '@a:s');
    final pushRemovals = LogoutRemovals();
    addTearDown(pushRemovals.dispose);
    final harness = _Harness(
      tester,
      [client],
      overrides: [pushRemovalsProvider.overrideWithValue(pushRemovals)],
    );
    final repository = harness.container.read(accountRepositoryProvider);
    await tester.runAsync(() async {
      await repository.markPushRemovalPending('a');
      await pushRemovals.remove(
        'a',
        RemovalSteps(
          remove: () async => throw StateError('push'),
          hold: () async {},
          settle: () async {},
        ),
        (_, _, _) {},
      );
    });
    expect(pushRemovals.failedIds, {'a'});

    await harness.run(() async {
      await harness.mount();
      // `initMatrix` listens to the login state of each account.
      await harness.settle();
      client.onLoginStateChanged.add(LoginState.loggedIn);
      await harness.settle();
    });

    expect(pushRemovals.failedIds, isEmpty);
    expect(await tester.runAsync(repository.pendingPushRemovals), isEmpty);
  });

  testWidgets('MatrixState sets the switch effects and the push teardown after '
      'the first build and clears them when it is disposed', (tester) async {
    final harness = _Harness(tester, [_BootClient('a', userID: '@a:s')]);
    final effects = harness.container.read(accountSwitchEffectsHolderProvider);
    expect(effects, isNull);

    await harness.run(() async {
      await harness.mount();
      expect(
        harness.container.read(accountSwitchEffectsHolderProvider),
        same(harness.matrix),
      );
      expect(harness.container.read(pushRemovalsControllerProvider), isNotNull);

      await harness.unmount();
    });

    expect(harness.container.read(accountSwitchEffectsHolderProvider), isNull);
    expect(harness.container.read(pushRemovalsControllerProvider), isNull);
  });

  testWidgets('a sync of the account left behind does not look up its '
      'support chat any more', (tester) async {
    final left = _BootClient('a', userID: '@a:s');
    final active = _BootClient('b', userID: '@b:s');
    final supportChat = _RecordingSupportChat();
    getIt.registerSingleton<CreateSupportChatInteractor>(supportChat);
    final harness = _Harness(tester, [left, active]);

    String? roomId;
    await harness.run(() async {
      await harness.mount();
      harness.matrix
        ..createSupportChat(left)
        ..createSupportChat(active);
      await tester.runAsync(() async {
        left.onSync.add(SyncUpdate(nextBatch: 'a1'));
        await Future<void>.delayed(Duration.zero);
        active.onSync.add(SyncUpdate(nextBatch: 'b1'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      // The lookup listens in the test zone: its events need a pump.
      await tester.pump();
      roomId = harness.matrix.supportChatRoomId;
      await harness.unmount();
    });

    expect(supportChat.lookedUp, ['b']);
    expect(roomId, '!support-b');
  });

  testWidgets('one account whose subscriptions fail does not stop the boot', (
    tester,
  ) async {
    final healthy = _BootClient('b', userID: '@b:s');
    final harness = _Harness(tester, [
      _BrokenBootClient('a', userID: '@a:s'),
      healthy,
    ]);

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
    });

    // The boot went on to the account after the broken one.
    expect(healthy.onLoginStateChanged.listened, isTrue);
  });

  testWidgets('the Do not disturb publisher starts for each account and '
      'stops with it', (tester) async {
    final first = _BootClient('a', userID: '@a:s');
    final second = _BootClient('b', userID: '@b:s');
    final harness = _Harness(tester, [first, second]);

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
      expect(harness.ownPresence.published, unorderedEquals(['a', 'b']));

      await tester.runAsync(
        () =>
            harness.matrix.loginHost.cancelSubscriptions(const AccountId('a')),
      );
      for (final client in [first, second]) {
        client.onAccountData.add(
          BasicEvent(type: EventTypes.PushRules, content: {}),
        );
      }
      await harness.settle();
    });

    expect(harness.ownPresence.published, unorderedEquals(['a', 'b', 'b']));
  });

  testWidgets('the launch starts the cache sweep once', (tester) async {
    final cachedFiles = _RecordingCachedFiles();
    final harness = _Harness(tester, [
      _BootClient('a', userID: '@a:s'),
    ], cachedFiles: cachedFiles);

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
    });

    expect(cachedFiles.calls, 1);
  });

  testWidgets('a cache sweep that fails is reported and the boot goes on', (
    tester,
  ) async {
    final reports = <String>[];
    final client = _BootClient('a', userID: '@a:s');
    final harness = _Harness(
      tester,
      [client],
      cachedFiles: _RecordingCachedFiles(
        error: const FileSystemException('sweep failed'),
      ),
      overrides: [
        reportFailureProvider.overrideWithValue(
          (error, stackTrace, what) => reports.add(what),
        ),
      ],
    );

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
    });

    expect(
      reports,
      contains('MatrixState: deletion of the expired cached files'),
    );
    expect(client.onLoginStateChanged.listened, isTrue);
  });

  testWidgets('registering the subscriptions listens to the login state '
      'before its first await', (tester) async {
    final client = _BootClient('a', userID: '@a:s');
    final harness = _Harness(tester, [client]);

    await harness.run(() async {
      await harness.mount();
      final host = harness.matrix.loginHost;
      await tester.runAsync(
        () => host.cancelSubscriptions(const AccountId('a')),
      );
      client.onLoginStateChanged.listened = false;

      final registering = host.registerSubscriptions(const AccountId('a'));

      // onLoginStateChanged does not replay: a login state sent before the
      // listen would be lost.
      expect(client.onLoginStateChanged.listened, isTrue);
      unawaited(registering);
      await harness.settle();
    });
  });

  testWidgets('a ToM configuration without identity server does not keep the '
      'one of the account before', (tester) async {
    _registerToM(_FakeToMConfigurationsRepository({}));
    final identity = getIt.get<DynamicUrlInterceptors>(
      instanceName: NetworkDI.identityServerUrlInterceptorName,
    );
    final harness = _Harness(
      tester,
      [_ToMClient('a', userID: '@a:s')],
      overrides: [
        phonebookResolverProvider.overrideWithValue(_NoopPhonebookResolver()),
      ],
    );

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
      identity.changeBaseUrl('https://id.a');
      harness.matrix.setUpToMServices(
        ToMServerInformation(baseUrl: Uri.parse('https://tom.b')),
        null,
      );
    });

    expect(identity.baseUrl, isNull);
  });

  testWidgets('a restored account with no stored ToM configuration still '
      'sets up the home server and authorization interceptors', (tester) async {
    final authorization = AuthorizationInterceptor();
    _registerToM(
      _FakeToMConfigurationsRepository({}),
      authorization: authorization,
    );
    final homeServer = getIt.get<DynamicUrlInterceptors>(
      instanceName: NetworkDI.homeServerUrlInterceptorName,
    );
    final harness = _Harness(
      tester,
      [_ToMClient('a', userID: '@a:s', server: Uri.parse('https://hs.a'))],
      overrides: [
        phonebookResolverProvider.overrideWithValue(_NoopPhonebookResolver()),
      ],
    );

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
    });

    late RequestOptions sent;
    final dio = Dio()
      ..interceptors.addAll([
        homeServer,
        authorization,
        InterceptorsWrapper(
          onRequest: (options, handler) {
            sent = options;
            handler.resolve(Response(requestOptions: options));
          },
        ),
      ]);
    await tester.runAsync(() => dio.post<void>('/_matrix/media/v3/upload'));

    expect(sent.uri, Uri.parse('https://hs.a/_matrix/media/v3/upload'));
    expect(sent.headers[HttpHeaders.authorizationHeader], 'Bearer token-a');
  });

  testWidgets('switching to an account with no stored ToM configuration does '
      'not keep the one of the account being left', (tester) async {
    final left = _ToMClient('a', userID: '@a:s');
    final target = _ToMClient(
      'b',
      userID: '@b:s',
      server: Uri.parse('https://hs.b'),
    );
    final authorization = AuthorizationInterceptor();
    final tomServer = _registerToM(
      _FakeToMConfigurationsRepository({'@a:s': _toM('https://tom.a')}),
      authorization: authorization,
    );
    final identity = getIt.get<DynamicUrlInterceptors>(
      instanceName: NetworkDI.identityServerUrlInterceptorName,
    );
    final homeServer = getIt.get<DynamicUrlInterceptors>(
      instanceName: NetworkDI.homeServerUrlInterceptorName,
    );
    final harness = _Harness(
      tester,
      [left, target],
      overrides: [
        phonebookResolverProvider.overrideWithValue(_NoopPhonebookResolver()),
      ],
    );

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
      // The boot may have set up the active account; start from a clean state.
      tomServer.changeBaseUrl(null);
      identity.changeBaseUrl('https://id.a');
      homeServer.changeBaseUrl('https://hs.a');
      authorization.accessToken = null;
      harness.container
          .read(accountSwitchEffectsHolderProvider.notifier)
          .set(_ToMOnlyEffects(harness.matrix));

      final result = await tester.runAsync(
        () => harness.matrix.setActiveClient(target),
      );
      expect(result, SetActiveClientState.success);
    });

    // The target has no configuration: nothing of account `a` stays bound.
    expect(tomServer.baseUrl, isNull);
    expect(identity.baseUrl, isNull);
    expect(homeServer.baseUrl, 'https://hs.b');
    expect(authorization.accessToken, 'token-b');
  });

  testWidgets('a switch does not write the access token to the logs', (
    tester,
  ) async {
    final left = _ToMClient('a', userID: '@a:s');
    final target = _ToMClient('b', userID: '@b:s');
    final authorization = AuthorizationInterceptor();
    _registerToM(
      _FakeToMConfigurationsRepository({}),
      authorization: authorization,
    );
    final harness = _Harness(
      tester,
      [left, target],
      overrides: [
        phonebookResolverProvider.overrideWithValue(_NoopPhonebookResolver()),
      ],
    );

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
      harness.container
          .read(accountSwitchEffectsHolderProvider.notifier)
          .set(_ToMOnlyEffects(harness.matrix));
      Logs().outputEvents.clear();

      await tester.runAsync(() => harness.matrix.setActiveClient(target));
    });

    expect(authorization.accessToken, 'token-b');
    expect(
      Logs().outputEvents.map((event) => event.title),
      everyElement(isNot(contains('token-b'))),
    );
  });

  group('a switch to an account whose homeserver cannot be reached', () {
    // Nothing can be fetched in the harness: `checkHomeserver` and the
    // well-known of the fake clients both fail, as they do offline.
    final serverA = Uri.parse('https://a.example');
    final serverB = Uri.parse('https://b.example');

    _Harness harnessOf(WidgetTester tester) => _Harness(
      tester,
      [
        _ToMClient('a', userID: '@a:s', server: serverA),
        _ToMClient('b', userID: '@b:s', server: serverB),
      ],
      overrides: [
        federationConfigurationsRepositoryProvider.overrideWithValue(
          _RecordingFederation(),
        ),
        phonebookResolverProvider.overrideWithValue(_NoopPhonebookResolver()),
      ],
    );

    _Harness summaryRestoreHarness(
      WidgetTester tester, {
      _NoopContactSync? contactSync,
    }) => _Harness(
      tester,
      [
        _ToMClient('a', userID: '@a:s', server: serverA),
        _ToMClient('b', userID: '@b:s', server: serverB),
      ],
      overrides: [
        federationConfigurationsRepositoryProvider.overrideWithValue(
          _RecordingFederation(),
        ),
        phonebookResolverProvider.overrideWithValue(_NoopPhonebookResolver()),
        contactSyncServiceProvider.overrideWith(
          (ref, _) => contactSync ?? _NoopContactSync(),
        ),
      ],
    );

    ToMConfigurations storedTokenLogin() => ToMConfigurations(
      tomServerInformation: ToMServerInformation(
        baseUrl: Uri.parse('https://tom.old'),
      ),
      loginType: LoginType.mLoginToken,
    );

    testWidgets('does not take the ToM server of the account it leaves', (
      tester,
    ) async {
      final repository = _FakeToMConfigurationsRepository({});
      final tomServer = _registerToM(repository);
      final harness = harnessOf(tester);

      await harness.run(() async {
        final coordinator = await harness.switchingWith(_ToMOnlyEffects.new);
        tomServer.changeBaseUrl(null);
        harness.matrix.loginHomeserverSummary = _summaryWithToM(
          'https://tom.a',
          homeserver: serverA.toString(),
        );
        await tester.runAsync(() => coordinator.apply(harness.clients[1]));
      });

      expect(repository.saved, isEmpty);
      expect(tomServer.baseUrl, isNull);
      expect(harness.matrix.loginHomeserverSummary, isNull);
    });

    testWidgets('publishes the cached discovery before the user info', (
      tester,
    ) async {
      final harness = _Harness(
        tester,
        [
          _ToMClient('a', userID: '@a:s', server: serverA),
          _CachedDiscoveryClient(
            'b',
            userID: '@b:s',
            server: serverB,
            wellKnown: {
              'm.homeserver': {'base_url': serverB.toString()},
              RtcFocus.rtcFociKey: [
                {'type': 'livekit', 'livekit_base_url': 'https://meet.b'},
              ],
            },
          ),
        ],
        overrides: [
          federationConfigurationsRepositoryProvider.overrideWithValue(
            _RecordingFederation(),
          ),
          phonebookResolverProvider.overrideWithValue(_NoopPhonebookResolver()),
        ],
      );
      late _DiscoveryEffects effects;

      await harness.run(() async {
        final coordinator = await harness.switchingWith(
          (matrix) => effects = _DiscoveryEffects(matrix),
        );
        await tester.runAsync(() => coordinator.apply(harness.clients[1]));
      });

      expect(effects.videoCallUrlAtUserInfo, 'https://meet.b');
    });

    testWidgets('keeps the summary held for its own homeserver', (
      tester,
    ) async {
      final repository = _FakeToMConfigurationsRepository({});
      final tomServer = _registerToM(repository);
      final harness = harnessOf(tester);

      await harness.run(() async {
        final coordinator = await harness.switchingWith(_ToMOnlyEffects.new);
        tomServer.changeBaseUrl(null);
        harness.matrix.loginHomeserverSummary = _summaryWithToM(
          'https://tom.b',
          homeserver: serverB.toString(),
        );
        await tester.runAsync(() => coordinator.apply(harness.clients[1]));
      });

      expect(repository.saved.keys, ['@b:s']);
      expect(tomServer.baseUrl, 'https://tom.b');
    });

    testWidgets('keeps the login type stored when it rebuilds the ToM '
        'configuration from the summary', (tester) async {
      final repository = _FakeToMConfigurationsRepository({
        '@b:s': storedTokenLogin(),
      });
      _registerToM(repository);
      final harness = summaryRestoreHarness(tester);

      await harness.run(() async {
        final coordinator = await harness.switchingWith(
          _ToMAndHomeserverEffects.new,
        );
        harness.matrix.loginHomeserverSummary = _summaryWithToM(
          'https://tom.b',
          homeserver: serverB.toString(),
        );
        await tester.runAsync(() => coordinator.apply(harness.clients[1]));
      });

      expect(repository.saved['@b:s']?.loginType, LoginType.mLoginToken);
    });

    testWidgets('does not overwrite the stored configuration when its read '
        'fails, and still refreshes the contacts', (tester) async {
      final repository = _HookedToMConfigurationsRepository(
        {'@b:s': storedTokenLogin()},
        userId: '@b:s',
        onRead: (read) {
          if (read == 2) throw StateError('read failed');
        },
      );
      _registerToM(repository);
      final contactSync = _NoopContactSync();
      final harness = summaryRestoreHarness(tester, contactSync: contactSync);

      await harness.run(() async {
        final coordinator = await harness.switchingWith(
          _ToMAndHomeserverEffects.new,
        );
        harness.matrix.loginHomeserverSummary = _summaryWithToM(
          'https://tom.b',
          homeserver: serverB.toString(),
        );
        await tester.runAsync(() => coordinator.apply(harness.clients[1]));
      });

      expect(repository.saved, isEmpty);
      // One from the switch, one from the summary restore.
      expect(contactSync.refreshes, 2);
    });

    testWidgets('saves the SSO issuer of the summary it started from', (
      tester,
    ) async {
      late _Harness harness;
      final repository = _HookedToMConfigurationsRepository(
        {'@b:s': storedTokenLogin()},
        userId: '@b:s',
        onRead: (read) {
          if (read != 2) return;
          harness.matrix.loginHomeserverSummary = _summaryWithToM(
            'https://tom.c',
            ssoIssuer: 'https://sso.c',
          );
        },
      );
      _registerToM(repository);
      harness = summaryRestoreHarness(tester);

      await harness.run(() async {
        final coordinator = await harness.switchingWith(
          _ToMAndHomeserverEffects.new,
        );
        harness.matrix.loginHomeserverSummary = _summaryWithToM(
          'https://tom.b',
          homeserver: serverB.toString(),
          ssoIssuer: 'https://sso.b',
        );
        await tester.runAsync(() => coordinator.apply(harness.clients[1]));
      });

      expect(repository.saved['@b:s']?.authUrl, 'https://sso.b');
    });
  });

  testWidgets('a superseded switch does not write the ToM configuration it '
      'read late', (tester) async {
    final repository = _GatedToMConfigurationsRepository(
      {'@c:s': _toM('https://tom.c')},
      gatedId: '@b:s',
      lateValue: _toM('https://tom.b'),
    );
    final tomServer = _registerToM(repository);

    final applied = await _ToMOvertaking(tester, repository.hold).run();

    expect(applied, isFalse);
    expect(tomServer.baseUrl, 'https://tom.c');
  });

  testWidgets('a superseded switch does not store the ToM configuration of the '
      'account that overtook it', (tester) async {
    final repository = _GatedToMConfigurationsRepository({
      '@c:s': _toM('https://tom.c'),
    }, gatedId: '@b:s');
    _registerToM(repository);
    final overtaking = _ToMOvertaking(tester, repository.hold);

    // The newer switch discovered its own ToM server into the summary the
    // fresh-install fallback of the stale one reads next.
    await overtaking.run(
      whenOvertaken: () => overtaking.harness.matrix.loginHomeserverSummary =
          _summaryWithToM('https://tom.c'),
    );

    expect(repository.saved, isEmpty);
  });

  testWidgets('a switch still current stores the ToM configuration it '
      'discovered', (tester) async {
    // The positive case of the test above: there, an empty `saved` means the
    // stale run was stopped, not that saving cannot work in this harness.
    final repository = _FakeToMConfigurationsRepository({});
    _registerToM(repository);
    // B has the homeserver the held summary describes, so the discovery of
    // the switch reuses it; without one the summary would not be B's.
    final harness = _toMHarness(tester, serverOfB: Uri.parse('https://c'));

    await harness.run(() async {
      final coordinator = await harness.switchingWith(_ToMOnlyEffects.new);
      harness.matrix.loginHomeserverSummary = _summaryWithToM('https://tom.c');
      await tester.runAsync(() => coordinator.apply(harness.clients[1]));
    });

    expect(repository.saved.keys, ['@b:s']);
    expect(
      repository.saved['@b:s']!.tomServerInformation.baseUrl,
      Uri.parse('https://tom.c'),
    );
  });

  group('the fresh-install fallback after a failed read', () {
    Future<_FakeToMConfigurationsRepository> discoverFor(
      WidgetTester tester, {
      required bool discoveryReadFails,
    }) async {
      final repository = _HookedToMConfigurationsRepository(
        {
          '@b:s': ToMConfigurations(
            tomServerInformation: ToMServerInformation(),
            loginType: LoginType.mLoginToken,
          ),
        },
        userId: '@b:s',
        onRead: (read) {
          // Reads 1 and 2 are the switch and the local lookup; the third is
          // the fallback's own read of the login type.
          if (read < 3 || discoveryReadFails) throw StateError('read failed');
        },
      );
      _registerToM(repository);
      final harness = _toMHarness(tester, serverOfB: Uri.parse('https://c'));

      await harness.run(() async {
        final coordinator = await harness.switchingWith(_ToMOnlyEffects.new);
        harness.matrix.loginHomeserverSummary = _summaryWithToM(
          'https://tom.c',
        );
        await tester.runAsync(() => coordinator.apply(harness.clients[1]));
      });
      return repository;
    }

    testWidgets('keeps the stored login type', (tester) async {
      final repository = await discoverFor(tester, discoveryReadFails: false);

      expect(repository.saved['@b:s']?.loginType, LoginType.mLoginToken);
    });

    testWidgets('saves nothing when the login type cannot be read', (
      tester,
    ) async {
      final repository = await discoverFor(tester, discoveryReadFails: true);

      expect(repository.saved, isEmpty);
    });
  });

  testWidgets('a superseded switch does not write the locale it resolved '
      'late', (tester) async {
    final stale = _BootClient('b', userID: '@b:s');
    final newer = _BootClient('c', userID: '@c:s');
    final languages = _GatedLanguageCacheManager();
    getIt.registerSingleton<LanguageCacheManager>(languages);
    addTearDown(() {
      LocalizationService.currentLocale.value =
          LocalizationService.defaultLocale;
    });
    final harness = _Harness(
      tester,
      [_BootClient('a', userID: '@a:s'), stale, newer],
      overrides: _languageOverrides(
        _FakeUserInfoRepository({'@b:s': 'fr', '@c:s': 'vi'}),
        languages,
      ),
    );

    await harness.run(() async {
      final coordinator = await harness.switchingWith(_UserInfoOnlyEffects.new);

      await tester.runAsync(() async {
        languages.hold.armed = true;
        unawaited(coordinator.apply(stale));
        await languages.hold.reached.future;
        // A locale write ends with a reassemble that waits for a frame, which
        // no test pumps: the runs are not awaited, their writes are.
        unawaited(coordinator.apply(newer));
        await _until(() => _languageCode() == 'vi');
        languages.hold.gate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
    });

    expect(_languageCode(), 'vi');
  });

  group('the language of the Common Settings', () {
    late _GatedLanguageCacheManager languages;
    late _FakeUserInfoRepository userInfo;

    setUp(() {
      languages = _GatedLanguageCacheManager();
      userInfo = _FakeUserInfoRepository({});
      getIt.registerSingleton<LanguageCacheManager>(languages);
    });

    tearDown(
      () => LocalizationService.currentLocale.value =
          LocalizationService.defaultLocale,
    );

    void resume(_Harness harness) =>
        harness.matrix.didChangeAppLifecycleState(AppLifecycleState.resumed);

    Future<void> withAApplied(
      WidgetTester tester,
      Future<void> Function(_Harness harness, AccountSwitchCoordinator c)
      body, {
      List<Client>? clients,
    }) async {
      final harness = _Harness(
        tester,
        clients ?? [_BootClient('a', userID: '@a:s')],
        overrides: _languageOverrides(userInfo, languages),
      );
      await harness.run(() async {
        final coordinator = await harness.switchingWith(
          _UserInfoOnlyEffects.new,
        );
        final a = harness.clients.first;
        await tester.runAsync(() async {
          unawaited(coordinator.apply(a));
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        for (var i = 0; i < 20 && !coordinator.isAppliedTo(a); i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
        expect(coordinator.isAppliedTo(a), isTrue);
        await tester.runAsync(() => body(harness, coordinator));
      });
    }

    Future<void> start(
      AccountSwitchCoordinator coordinator,
      Client client,
    ) async {
      final lookups = userInfo.lookups.length;
      unawaited(coordinator.apply(client));
      await _until(() => userInfo.lookups.length > lookups);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    Future<void> resumeAndSettle(_Harness harness) async {
      final refreshes = userInfo.refreshes.length;
      resume(harness);
      await _until(() => userInfo.refreshes.length > refreshes);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    testWidgets('is the default at the first sign-in', (tester) async {
      userInfo.languages['@a:s'] = 'fr-FR';

      await withAApplied(tester, (_, _) async {});

      expect(_languageCode(), 'fr');
      expect(languages.shared, {'@a:s': 'fr'});
    });

    testWidgets('replaces the picked one when the app never received it', (
      tester,
    ) async {
      userInfo.languages['@a:s'] = 'vi';
      languages.stored = const Locale('fr');

      await withAApplied(tester, (_, _) async {});

      expect(_languageCode(), 'vi');
      expect(languages.stored, isNull);
      expect(languages.shared, {'@a:s': 'vi'});
    });

    testWidgets('leaves a language picked since after a restart', (
      tester,
    ) async {
      userInfo.languages['@a:s'] = 'vi';

      await withAApplied(tester, (harness, coordinator) async {
        languages.stored = const Locale('fr');
        await start(coordinator, harness.clients.first);
      });

      expect(_languageCode(), 'fr');
      expect(languages.stored, const Locale('fr'));
    });

    testWidgets('leaves a language picked since when the app resumes', (
      tester,
    ) async {
      userInfo.languages['@a:s'] = 'vi';

      await withAApplied(tester, (harness, _) async {
        languages.stored = const Locale('fr');
        LocalizationService.currentLocale.value = const Locale('fr');
        await resumeAndSettle(harness);
      });

      expect(userInfo.refreshes, ['@a:s']);
      expect(_languageCode(), 'fr');
      expect(languages.stored, const Locale('fr'));
    });

    testWidgets('leaves the picked one when only its region changes', (
      tester,
    ) async {
      userInfo.languages['@a:s'] = 'vi';

      await withAApplied(tester, (harness, coordinator) async {
        languages.stored = const Locale('fr');
        userInfo.languages['@a:s'] = 'vi-VN';
        await start(coordinator, harness.clients.first);
      });

      expect(_languageCode(), 'fr');
    });

    testWidgets('wins when it changed while the app was closed', (
      tester,
    ) async {
      userInfo.languages['@a:s'] = 'vi';

      await withAApplied(tester, (harness, coordinator) async {
        languages.stored = const Locale('fr');
        userInfo.languages['@a:s'] = 'ru';
        await start(coordinator, harness.clients.first);
      });

      expect(_languageCode(), 'ru');
      expect(languages.stored, isNull);
      expect(languages.shared, {'@a:s': 'ru'});
    });

    testWidgets('wins when the app resumes after it changed', (tester) async {
      userInfo.languages['@a:s'] = 'vi';

      await withAApplied(tester, (harness, _) async {
        languages.stored = const Locale('fr');
        LocalizationService.currentLocale.value = const Locale('fr');
        userInfo.languages['@a:s'] = 'ru';
        await resumeAndSettle(harness);
      });

      expect(userInfo.refreshes, ['@a:s']);
      expect(_languageCode(), 'ru');
      expect(languages.stored, isNull);
      expect(languages.shared, {'@a:s': 'ru'});
    });

    for (final (name, stored, shown) in [
      ('its removal leaves the picked one', const Locale('ru'), 'ru'),
      ('its removal brings back the one of the phone', null, 'en'),
    ]) {
      testWidgets(name, (tester) async {
        userInfo.languages['@a:s'] = 'vi';

        await withAApplied(tester, (harness, _) async {
          languages.stored = stored;
          userInfo.languages['@a:s'] = null;
          await resumeAndSettle(harness);
        });

        expect(_languageCode(), shown);
        expect(languages.stored, stored);
        expect(languages.shared, isEmpty);
      });
    }

    testWidgets('leaves the picked one when the app lacks the new one', (
      tester,
    ) async {
      userInfo.languages['@a:s'] = 'vi';

      await withAApplied(tester, (harness, _) async {
        languages.stored = const Locale('fr');
        userInfo.languages['@a:s'] = 'de';
        await resumeAndSettle(harness);
      });

      expect(_languageCode(), 'fr');
      expect(languages.shared, isEmpty);
    });

    testWidgets('is the one of each account, until one is picked', (
      tester,
    ) async {
      userInfo.languages.addAll({'@a:s': 'fr', '@b:s': 'vi'});
      final shown = <String>[];

      await withAApplied(
        tester,
        clients: [
          _BootClient('a', userID: '@a:s'),
          _BootClient('b', userID: '@b:s'),
        ],
        (harness, coordinator) async {
          final [a, b] = harness.clients;
          for (final client in [b, a]) {
            await start(coordinator, client);
            shown.add(_languageCode());
          }
          languages.stored = const Locale('ru');
          for (final client in [b, a]) {
            await start(coordinator, client);
            shown.add(_languageCode());
          }
        },
      );

      expect(shown, ['vi', 'fr', 'ru', 'ru']);
      expect(languages.shared, {'@a:s': 'fr', '@b:s': 'vi'});
    });

    for (final (name, summary, kept) in [
      ('is forgotten without ToM', _summaryWithoutToM('https://hs.b'), false),
      (
        'is kept while ToM is unreachable',
        _summaryWithToM('https://tom.b', homeserver: 'https://hs.b'),
        true,
      ),
      (
        'is kept when only another homeserver is known to have no ToM',
        _summaryWithoutToM('https://hs.a'),
        true,
      ),
      ('is kept when the homeserver is unknown', null, true),
    ]) {
      testWidgets(name, (tester) async {
        languages.shared['@b:s'] = 'fr';

        await withAApplied(
          tester,
          clients: [
            _BootClient('a', userID: '@a:s'),
            _ToMClient('b', userID: '@b:s', server: Uri.parse('https://hs.b')),
          ],
          (harness, coordinator) async {
            userInfo.fails = true;
            harness.matrix.loginHomeserverSummary = summary;
            await start(coordinator, harness.clients[1]);
          },
        );

        expect(_languageCode(), kept ? 'fr' : 'en');
        expect(languages.shared, kept ? {'@b:s': 'fr'} : isEmpty);
      });
    }

    testWidgets('leaves the picked one while ToM is unreachable', (
      tester,
    ) async {
      userInfo.languages['@a:s'] = 'vi';

      await withAApplied(tester, (harness, coordinator) async {
        languages.stored = const Locale('fr');
        userInfo.fails = true;
        await start(coordinator, harness.clients.first);
        await resumeAndSettle(harness);
      });

      expect(_languageCode(), 'fr');
      expect(languages.stored, const Locale('fr'));
      expect(languages.shared, {'@a:s': 'vi'});
    });

    testWidgets('stays kept when neither ToM nor the device can tell it', (
      tester,
    ) async {
      userInfo.languages['@a:s'] = 'vi';

      await withAApplied(tester, (harness, coordinator) async {
        userInfo.fails = true;
        languages.readFails = true;
        await start(coordinator, harness.clients.first);
      });

      expect(languages.shared, {'@a:s': 'vi'});
    });

    testWidgets('leaves the picked one when the last one cannot be read', (
      tester,
    ) async {
      userInfo.languages['@a:s'] = 'vi';

      await withAApplied(tester, (harness, coordinator) async {
        languages
          ..stored = const Locale('fr')
          ..readFails = true;
        await start(coordinator, harness.clients.first);
      });

      expect(_languageCode(), 'fr');
      expect(languages.stored, const Locale('fr'));
    });

    testWidgets('is applied even when it cannot be kept', (tester) async {
      userInfo.languages['@a:s'] = 'vi';
      languages.writeFails = true;

      await withAApplied(tester, (_, _) async {});

      expect(_languageCode(), 'vi');
    });

    testWidgets('an older read on resume does not override a newer one', (
      tester,
    ) async {
      await withAApplied(tester, (harness, _) async {
        userInfo
          ..languages['@a:s'] = 'vi'
          ..firstRefreshHold = Completer<void>.sync();
        resume(harness);
        await _until(() => userInfo.refreshes.length == 1);
        userInfo.languages['@a:s'] = 'ru';
        resume(harness);
        await _until(() => _languageCode() == 'ru');
        userInfo.firstRefreshHold!.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      expect(_languageCode(), 'ru');
    });

    testWidgets('a resume answered after a newer lookup does not undo it', (
      tester,
    ) async {
      await withAApplied(tester, (harness, coordinator) async {
        userInfo
          ..languages['@a:s'] = 'vi'
          ..firstRefreshHold = Completer<void>.sync();
        resume(harness);
        await _until(() => userInfo.refreshes.length == 1);
        userInfo.languages['@a:s'] = 'ru';
        unawaited(coordinator.apply(harness.clients.first));
        await _until(() => _languageCode() == 'ru');
        userInfo.firstRefreshHold!.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      expect(_languageCode(), 'ru');
      expect(languages.shared, {'@a:s': 'ru'});
    });

    testWidgets('is not read on resume while its account is being applied', (
      tester,
    ) async {
      await withAApplied(tester, (harness, coordinator) async {
        userInfo.firstLookupHold = Completer<void>.sync();
        final lookups = userInfo.lookups.length;
        unawaited(coordinator.apply(harness.clients.first));
        await _until(() => userInfo.lookups.length > lookups);
        resume(harness);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });

      expect(userInfo.refreshes, isEmpty);
    });

    testWidgets('is not read on resume while switching to another account', (
      tester,
    ) async {
      await withAApplied(
        tester,
        clients: [
          _BootClient('a', userID: '@a:s'),
          _BootClient('b', userID: '@b:s'),
        ],
        (harness, coordinator) async {
          userInfo.firstLookupHold = Completer<void>.sync();
          final lookups = userInfo.lookups.length;
          unawaited(coordinator.apply(harness.clients[1]));
          await _until(() => userInfo.lookups.length > lookups);
          resume(harness);
          await Future<void>.delayed(const Duration(milliseconds: 50));
        },
      );

      expect(userInfo.refreshes, isEmpty);
    });
  });

  group('a switch that is overtaken stops writing the shared state', () {
    // The switch to `stale` is held and the one to `c` overtakes it; `stale`
    // goes on when the hold opens and must leave what `c` wrote.
    Future<void> overtakeWith(
      _Harness harness,
      AccountSwitchEffects Function(MatrixState matrix) effects,
      _Hold hold, {
      int stale = 1,
      void Function()? afterBoot,
    }) async {
      final coordinator = await harness.switchingWith(effects);
      afterBoot?.call();
      await harness.tester.runAsync(() async {
        hold.armed = true;
        final older = coordinator.apply(harness.clients[stale]);
        await hold.reached.future;
        await coordinator.apply(harness.clients[2]);
        hold.gate.complete();
        await older;
      });
    }

    testWidgets('the homeserver summary of the account that overtook it '
        'stays', (tester) async {
      final hold = _Hold();
      // `a` is the active account, so only the token tells its late result
      // from the one of the account that is wanted.
      final harness = _Harness(tester, [
        _WellKnownClient('a', userID: '@a:s', hold: hold),
        _WellKnownClient('b', userID: '@b:s'),
        _WellKnownClient('c', userID: '@c:s'),
      ]);

      await harness.run(() async {
        await overtakeWith(
          harness,
          _HomeserverOnlyEffects.new,
          hold,
          stale: 0,
          // After the boot, which would otherwise fetch the well-known of the
          // active account in the fake-async zone.
          afterBoot: () => harness.clients.cast<_WellKnownClient>().forEach(
            (client) => client
              ..announce()
              ..useNetwork(),
          ),
        );

        expect(
          harness
              .matrix
              .loginHomeserverSummary
              ?.discoveryInformation
              ?.mHomeserver
              .baseUrl,
          _announcedBy('c'),
        );
      });
    });

    testWidgets('the account that overtook it stays the persisted one', (
      tester,
    ) async {
      final hold = _Hold();
      final harness = _Harness(tester, [
        _BootClient('a', userID: '@a:s'),
        _BootClient('b', userID: '@b:s'),
        _BootClient('c', userID: '@c:s'),
      ]);

      await harness.run(() async {
        await overtakeWith(
          harness,
          (matrix) => _PersistingEffects(matrix, hold),
          hold,
        );

        final persisted = await tester.runAsync(
          () => harness.container
              .read(accountRepositoryProvider)
              .persistedActiveUserId(),
        );
        expect(persisted, '@c:s');
      });
    });

    testWidgets('the ToM configuration read first by the switch that was '
        'overtaken is not applied', (tester) async {
      final repository = _GatedToMConfigurationsRepository(
        {'@b:s': _toM('https://tom.b'), '@c:s': _toM('https://tom.c')},
        gatedId: '@b:s',
        heldRead: 1,
        lateValue: _toM('https://tom.b'),
      );
      final tomServer = _registerToM(repository);

      final applied = await _ToMOvertaking(tester, repository.hold).run();

      expect(applied, isFalse);
      expect(tomServer.baseUrl, 'https://tom.c');
    });
  });

  group('a switch request that is overtaken', () {
    /// `a` is active; the switch to `b` is held at its ToM read and the one to
    /// `c` overtakes it. Returns what [first] answered for `b`.
    Future<T?> overtaken<T>(
      WidgetTester tester,
      Future<T> Function(_Harness harness, Client b) first,
    ) async {
      final repository = _GatedToMConfigurationsRepository(
        {'@b:s': _toM('https://tom.b'), '@c:s': _toM('https://tom.c')},
        gatedId: '@b:s',
        heldRead: 1,
      );
      _registerToM(repository);
      final harness = _toMHarness(tester);
      T? answer;
      await harness.run(() async {
        await harness.switchingWith(_ToMOnlyEffects.new);
        await tester.runAsync(() async {
          repository.hold.armed = true;
          final pending = first(harness, harness.clients[1]);
          await repository.hold.reached.future;
          expect(
            await harness.matrix.setActiveClient(harness.clients[2]),
            SetActiveClientState.success,
          );
          repository.hold.gate.complete();
          answer = await pending;
        });
      });
      return answer;
    }

    testWidgets('is answered as superseded, not as unavailable', (
      tester,
    ) async {
      final answer = await overtaken(
        tester,
        (harness, b) => harness.matrix.setActiveClient(b),
      );

      expect(answer, SetActiveClientState.superseded);
    });

    testWidgets('does not undo the login that asked for it', (tester) async {
      final answer = await overtaken(
        tester,
        (harness, b) => harness.matrix.loginHost.switchTo(b),
      );

      expect(answer, isTrue);
    });
  });

  testWidgets('a boot read that a switch overtakes does not apply the '
      'configuration of the account it left', (tester) async {
    final repository = _GatedToMConfigurationsRepository(
      {'@b:s': _toM('https://tom.b')},
      gatedId: '@a:s',
      lateValue: _toM('https://tom.a'),
      heldRead: 1,
    );
    final tomServer = _registerToM(repository);
    final harness = _toMHarness(tester);

    await harness.run(() async {
      repository.hold.armed = true;
      await harness.mount();
      await harness.settle();
      harness.container
          .read(accountSwitchEffectsHolderProvider.notifier)
          .set(_ToMOnlyEffects(harness.matrix));
      await tester.runAsync(() async {
        await repository.hold.reached.future;
        await harness.matrix.setActiveClient(harness.clients[1]);
        repository.hold.gate.complete();
        await Future<void>.delayed(Duration.zero);
      });
    });

    expect(tomServer.baseUrl, 'https://tom.b');
  });

  testWidgets('an account is not settled while a switch away from it runs', (
    tester,
  ) async {
    final repository = _GatedToMConfigurationsRepository(
      {'@b:s': _toM('https://tom.b')},
      gatedId: '@b:s',
      heldRead: 1,
    );
    _registerToM(repository);
    final harness = _toMHarness(tester);
    final origin = harness.clients[0];
    final target = harness.clients[1];
    late List<bool> whileSwitching;

    await harness.run(() async {
      await harness.switchingWith(_ToMOnlyEffects.new);
      expect(harness.matrix.isSettledOn(origin), isTrue);
      await tester.runAsync(() async {
        repository.hold.armed = true;
        final switching = harness.matrix.setActiveClient(target);
        await repository.hold.reached.future;
        whileSwitching = [
          harness.matrix.isSettledOn(origin),
          harness.matrix.isSettledOn(target),
        ];
        repository.hold.gate.complete();
        await switching;
      });
      expect(harness.matrix.isSettledOn(target), isTrue);
      expect(harness.matrix.isSettledOn(origin), isFalse);
    });

    expect(whileSwitching, [false, false]);
  });

  group('the logout hand-over of MatrixState', () {
    testWidgets('logging the active account out activates the next one and '
        'applies its effects', (tester) async {
      final hand = _activeAndNext(tester);

      late _RecordingEffects effects;
      await hand.harness.run(() async {
        final recorded = await _recordedSwitch(hand.harness);
        effects = recorded.effects;
        expect(
          hand.harness.container.read(activeMatrixClientProvider),
          hand.active,
        );

        await _logoutAndWait(
          hand.harness,
          hand.active,
          () => recorded.coordinator.isAppliedTo(hand.next),
        );
        await hand.harness.unmount();
      });

      // `_removeLoggedOutAccount` removed `a`, then `_activateAfterLogout`
      // applied the effects of the account that took its place.
      _expectActive(hand.harness, hand.next, effects, 'b');
    });

    testWidgets('logging the last account out goes to the logged-out flow and '
        'applies no effects', (tester) async {
      final last = _BootClient('a', userID: '@a:s');
      final harness = _handoverHarness(tester, [last]);

      late _RecordingEffects effects;
      late AccountSwitchCoordinator coordinator;
      await harness.run(() async {
        final recorded = await _recordedSwitch(harness);
        coordinator = recorded.coordinator;
        effects = recorded.effects;

        await _logoutAndWait(
          harness,
          last,
          () => harness.container.read(accountsProvider) is! Active,
        );
      });

      expect(harness.container.read(accountsProvider), isA<LastLoggedOut>());
      expect(harness.container.read(activeMatrixClientProvider), isNull);
      expect(coordinator.isAppliedTo(last), isFalse);
      expect(effects.applied, isEmpty);
    });

    for (final (reason, ended) in [
      (SessionClearReason.unknownToken, true),
      (SessionClearReason.softLogoutRefreshFailed, true),
      (SessionClearReason.logout, false),
    ]) {
      testWidgets('the last logout after a ${reason.name} clear tells the '
          'welcome screen whether the server ended the session', (
        tester,
      ) async {
        final last = _BootClient('a', userID: '@a:s');
        final harness = _handoverHarness(tester, [last]);

        await harness.run(() async {
          await _recordedSwitch(harness);
          last.onSessionCleared.add(reason);
          await _logoutAndWait(
            harness,
            last,
            () => harness.container.read(accountsProvider) is! Active,
          );
        });

        final uri = TwakeApp.router.routeInformationProvider.value.uri;
        expect(uri.path, '/home/twakeWelcome');
        expect(uri.queryParameters['session-ended'], ended ? 'true' : isNull);
      });
    }

    testWidgets('an account whose session the server ended is named in the '
        'logout toast', (tester) async {
      final hand = _activeAndNext(tester);
      const said =
          'Your session for @a:s has ended on the server. Sign in again to '
          'continue.';

      await hand.harness.run(() async {
        final recorded = await _recordedSwitch(hand.harness);
        hand.active.onSessionCleared.add(SessionClearReason.unknownToken);
        await _logoutAndWait(
          hand.harness,
          hand.active,
          () => recorded.coordinator.isAppliedTo(hand.next),
        );
        await _pumpUntil(
          hand.harness,
          () => find.text(said).evaluate().isNotEmpty,
        );
        expect(find.text(said), findsOneWidget);
        await hand.harness.unmount();
      });
    });

    testWidgets('a session the server ended while the update gate hides the '
        'app still hands over to the next account', (tester) async {
      final hand = _activeAndNext(tester);

      await hand.harness.run(() async {
        final recorded = await _recordedSwitch(hand.harness, gated: true);
        expect(TwakeApp.routerKey.currentContext, isNull);
        hand.active.onSessionCleared.add(SessionClearReason.unknownToken);
        await _logoutAndWait(
          hand.harness,
          hand.active,
          () => recorded.coordinator.isAppliedTo(hand.next),
        );

        expect(recorded.coordinator.isAppliedTo(hand.next), isTrue);
        expect(
          hand.harness.container.read(activeMatrixClientProvider),
          hand.next,
        );
        await hand.harness.unmount();
      });
    });

    testWidgets('an inactive account whose session the server ended is named '
        'and the active one stays', (tester) async {
      final hand = _activeAndNext(tester);
      const said =
          'Your session for @b:s has ended on the server. Sign in again to '
          'continue.';

      await hand.harness.run(() async {
        await _recordedSwitch(hand.harness);
        hand.next.onSessionCleared.add(SessionClearReason.unknownToken);
        await _logoutAndWait(
          hand.harness,
          hand.next,
          () => find.text(said).evaluate().isNotEmpty,
        );
        expect(find.text(said), findsOneWidget);
        expect(
          hand.harness.container.read(activeMatrixClientProvider),
          hand.active,
        );
        await hand.harness.unmount();
      });
    });

    testWidgets(
      'an account the server ended during the last logout is told by the welcome screen',
      (tester) async {
        final active = _BootClient('a', userID: '@a:s');
        final next = _BootClient('b', userID: '@b:s');
        final contacts = {
          '@a:s': _HeldContactSync(Completer<void>()),
          '@b:s': _HeldContactSync(Completer<void>()),
        };
        final harness = _Harness(
          tester,
          [active, next],
          overrides: [
            phonebookResolverProvider.overrideWithValue(
              _NoopPhonebookResolver(),
            ),
            contactSyncServiceProvider.overrideWith(
              (ref, owner) => contacts[owner]!,
            ),
          ],
        );

        await harness.run(() async {
          await _recordedSwitch(harness);
          next.onSessionCleared.add(SessionClearReason.unknownToken);
          next.onLoginStateChanged.add(LoginState.loggedOut);
          await _pumpUntil(
            harness,
            () => harness.container.read(accountsProvider).accounts.length == 1,
          );
          // The last logout has started and still lists its account as active.
          await _logoutAndWait(
            harness,
            active,
            () => contacts['@a:s']!.clearing,
          );
          expect(harness.container.read(accountsProvider), isA<Active>());
          contacts['@b:s']!.held.complete();
          await tester.pump();
          await tester.pump();
          expect(find.textContaining('has ended on the server'), findsNothing);

          contacts['@a:s']!.held.complete();
          await _pumpUntil(
            harness,
            () => harness.container.read(accountsProvider) is! Active,
          );
          expect(find.textContaining('has ended on the server'), findsNothing);
          final welcome = TwakeApp.router.routeInformationProvider.value.uri;
          expect(welcome.path, '/home/twakeWelcome');
          expect(welcome.queryParameters['session-ended'], 'true');
          await harness.unmount();
        });
      },
    );

    testWidgets('an account the server soft-logged out is named', (
      tester,
    ) async {
      final hand = _activeAndNext(tester);
      const said =
          'Your session for @b:s has ended on the server. Sign in again to '
          'continue.';

      await hand.harness.run(() async {
        await _recordedSwitch(hand.harness);
        hand.next.onLoginStateChanged.add(LoginState.softLoggedOut);
        await _pumpUntil(
          hand.harness,
          () => find.text(said).evaluate().isNotEmpty,
        );
        expect(find.text(said), findsOneWidget);
        await hand.harness.unmount();
      });
    });

    ({
      _ExpiringClient active,
      _ExpiringClient next,
      _Harness harness,
      List<String> checks,
    })
    expiring(
      WidgetTester tester, {
      bool canRefresh = true,
      bool unreadable = false,
      AuthorizationInterceptor? authorization,
      bool single = false,
    }) {
      final active = _ExpiringClient('a', userID: '@a:s');
      final next = _ExpiringClient('b', userID: '@b:s');
      final dataSource = FakeAccountClientDataSource()
        ..failCanRefreshToken = unreadable;
      if (canRefresh) dataSource.refreshable.addAll(['a', 'b']);
      return (
        active: active,
        next: next,
        checks: dataSource.refreshTokenChecks,
        harness: _Harness(
          tester,
          single ? [active] : [active, next],
          accountClientDataSource: dataSource,
          overrides: [
            phonebookResolverProvider.overrideWithValue(
              _NoopPhonebookResolver(),
            ),
            authorizationInterceptorProvider.overrideWithValue(
              authorization ?? AuthorizationInterceptor(),
            ),
          ],
        ),
      );
    }

    const bEnded =
        'Your session for @b:s has ended on the server. Sign in again to '
        'continue.';

    testWidgets('an account whose token is refreshed stays and is not set up '
        'again', (tester) async {
      final hand = expiring(tester);

      await hand.harness.run(() async {
        await _recordedSwitch(hand.harness);
        hand.next.onLoginStateChanged.add(LoginState.softLoggedOut);
        await _pumpUntil(hand.harness, () => false);
        hand.next.onLoginStateChanged.add(LoginState.loggedIn);
        await _pumpUntil(hand.harness, () => false);

        expect(find.textContaining('has ended on the server'), findsNothing);
        final container = hand.harness.container;
        expect(
          container
              .read(accountsProvider)
              .accounts
              .singleWhere((account) => account.id == 'b')
              .isLoggedIn,
          isTrue,
        );
        expect(container.read(loginSessionsProvider).sessionOf('b'), isNull);
        expect(container.read(activeMatrixClientProvider), hand.active);
        await hand.harness.unmount();
      });
    });

    testWidgets('the refreshed token of the active account reaches the '
        'authorization interceptor', (tester) async {
      final authorization = AuthorizationInterceptor()..accessToken = 'old';
      final hand = expiring(tester, authorization: authorization);

      await hand.harness.run(() async {
        await _recordedSwitch(hand.harness);
        hand.active.onLoginStateChanged.add(LoginState.softLoggedOut);
        await _pumpUntil(hand.harness, () => false);
        hand.active.accessToken = 'new';
        hand.active.onLoginStateChanged.add(LoginState.loggedIn);
        await _pumpUntil(hand.harness, () => false);

        expect(authorization.accessToken, 'new');
        await hand.harness.unmount();
      });
    });

    testWidgets('an account whose refresh token cannot be read is kept', (
      tester,
    ) async {
      final hand = expiring(tester, unreadable: true);

      await hand.harness.run(() async {
        await _recordedSwitch(hand.harness);
        hand.next.onLoginStateChanged.add(LoginState.softLoggedOut);
        await _pumpUntil(
          hand.harness,
          () => find.text(bEnded).evaluate().isNotEmpty,
        );

        expect(find.text(bEnded), findsNothing);
        final accounts = hand.harness.container.read(accountsProvider).accounts;
        expect(accounts.map((account) => account.id), containsAll(['a', 'b']));
        expect(hand.harness.container.read(accountsProvider), isA<Active>());
        await hand.harness.unmount();
      });
    });

    testWidgets('an account whose refresh token cannot be read is refreshed '
        'when it logs in again', (tester) async {
      final hand = expiring(tester, unreadable: true);

      await hand.harness.run(() async {
        await _recordedSwitch(hand.harness);
        hand.next.onLoginStateChanged.add(LoginState.softLoggedOut);
        await _pumpUntil(hand.harness, () => hand.checks.contains('b'));
        hand.next.onLoginStateChanged.add(LoginState.loggedIn);
        await _pumpUntil(
          hand.harness,
          () => find
              .textContaining('has ended on the server')
              .evaluate()
              .isNotEmpty,
        );

        expect(find.textContaining('has ended on the server'), findsNothing);
        final container = hand.harness.container;
        expect(
          container
              .read(accountsProvider)
              .accounts
              .singleWhere((account) => account.id == 'b')
              .isLoggedIn,
          isTrue,
        );
        expect(container.read(loginSessionsProvider).sessionOf('b'), isNull);
        await hand.harness.unmount();
      });
    });

    testWidgets('the only account whose refresh token cannot be read is not '
        'logged out', (tester) async {
      final hand = expiring(tester, unreadable: true, single: true);

      await hand.harness.run(() async {
        await _recordedSwitch(hand.harness);
        final before = TwakeApp.router.routeInformationProvider.value.uri;
        hand.active.onLoginStateChanged.add(LoginState.softLoggedOut);
        await _pumpUntil(
          hand.harness,
          () => hand.harness.container.read(accountsProvider) is! Active,
        );

        expect(hand.harness.container.read(accountsProvider), isA<Active>());
        expect(find.textContaining('has ended on the server'), findsNothing);
        expect(TwakeApp.router.routeInformationProvider.value.uri, before);
        await hand.harness.unmount();
      });
    });

    testWidgets('an account whose token refresh fails is named', (
      tester,
    ) async {
      final hand = expiring(tester);

      await hand.harness.run(() async {
        await _recordedSwitch(hand.harness);
        hand.next.onLoginStateChanged.add(LoginState.softLoggedOut);
        await _pumpUntil(hand.harness, () => false);
        hand.next.onSessionCleared.add(
          SessionClearReason.softLogoutRefreshFailed,
        );
        await _logoutAndWait(
          hand.harness,
          hand.next,
          () => find.text(bEnded).evaluate().isNotEmpty,
        );
        expect(find.text(bEnded), findsOneWidget);
        await hand.harness.unmount();
      });
    });

    testWidgets(
      'an account whose token cannot be refreshed ends the session at '
      'the soft logout',
      (tester) async {
        final hand = expiring(tester, canRefresh: false);

        await hand.harness.run(() async {
          await _recordedSwitch(hand.harness);
          hand.next.onLoginStateChanged.add(LoginState.softLoggedOut);
          await _pumpUntil(
            hand.harness,
            () => find.text(bEnded).evaluate().isNotEmpty,
          );
          expect(find.text(bEnded), findsOneWidget);
          await hand.harness.unmount();
        });
      },
    );

    testWidgets('a quiet logout after a server clear stays silent', (
      tester,
    ) async {
      final hand = _activeAndNext(tester);

      await hand.harness.run(() async {
        await _recordedSwitch(hand.harness);
        hand.harness.container.read(quietLogoutsProvider).announce('a');
        hand.active.onSessionCleared.add(SessionClearReason.unknownToken);
        await _logoutAndWait(hand.harness, hand.active, () => false);
        expect(find.textContaining('has ended on the server'), findsNothing);
        expect(find.text('Signed out of one of your accounts.'), findsNothing);
        expect(
          hand.harness.container.read(activeMatrixClientProvider),
          hand.active,
        );
        await hand.harness.unmount();
      });
    });

    testWidgets('the last logout forgets the shared language', (tester) async {
      final languages = _GatedLanguageCacheManager()..shared['@a:s'] = 'fr';
      final last = _BootClient('a', userID: '@a:s');
      final harness = _handoverHarness(tester, [last], languages: languages);

      await harness.run(() async {
        await _recordedSwitch(harness);
        await _logoutAndWait(
          harness,
          last,
          () => harness.container.read(accountsProvider) is LastLoggedOut,
        );
      });

      expect(languages.shared, isEmpty);
    });

    testWidgets('logging out one of two accounts forgets only its language', (
      tester,
    ) async {
      final languages = _GatedLanguageCacheManager()
        ..shared.addAll({'@a:s': 'fr', '@b:s': 'vi'});
      final active = _BootClient('a', userID: '@a:s');
      final harness = _handoverHarness(tester, [
        active,
        _BootClient('b', userID: '@b:s'),
      ], languages: languages);

      await harness.run(() async {
        await _recordedSwitch(harness);
        await _logoutAndWait(
          harness,
          active,
          () => !languages.shared.containsKey('@a:s'),
        );
        await harness.unmount();
      });

      expect(languages.shared, {'@b:s': 'vi'});
    });

    testWidgets('the last logout deletes the downloaded files', (tester) async {
      final files = _downloadedFiles();
      final tom = _CountingToMDatabase();
      getIt.registerSingleton<HiveCollectionToMDatabase>(tom);
      final last = _BootClient('a', userID: '@a:s');
      final harness = _handoverHarness(tester, [last]);

      await harness.run(() async {
        await _recordedSwitch(harness);
        await _logoutAndWait(harness, last, () => tom.clears > 0);
        await _pumpUntil(
          harness,
          () => files.downloads.every((f) => !f.existsSync()),
        );
      });

      expect(files.downloads.where((f) => f.existsSync()), isEmpty);
      expect(files.other.existsSync(), isTrue);
    });

    testWidgets('logging out one of two accounts keeps the downloaded files', (
      tester,
    ) async {
      final files = _downloadedFiles();
      final hand = _activeAndNext(tester);

      await hand.harness.run(() async {
        final recorded = await _recordedSwitch(hand.harness);
        await _logoutAndWait(
          hand.harness,
          hand.active,
          () => recorded.coordinator.isAppliedTo(hand.next),
        );
        await _pumpUntil(hand.harness, () => false);
        await hand.harness.unmount();
      });

      expect(files.downloads.where((f) => f.existsSync()), files.downloads);
    });

    testWidgets('the last logout unmounts the screens reading the client '
        'before the accounts drop it', (tester) async {
      final last = _BootClient('a', userID: '@a:s');
      final tom = _CountingToMDatabase();
      getIt.registerSingleton<HiveCollectionToMDatabase>(tom);
      final harness = _handoverHarness(tester, [last]);
      final events = <String>[];
      final locationsWhenDropped = <String>[];
      final entering = MaterialPageRoute<void>(
        builder: (_) => const SizedBox(),
      );
      late AccountsState whileEntering;

      await harness.run(() async {
        await _recordedSwitch(harness);
        harness.container.listen(accountsProvider, (_, next) {
          if (next is! Active) {
            events.add('client dropped');
            locationsWhenDropped.add(
              TwakeApp.router.routeInformationProvider.value.uri.path,
            );
          }
        });
        final navigator = TwakeApp.routerKey.currentState!;
        unawaited(
          navigator.push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  _ClientReader(onDispose: () => events.add('reader disposed')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // The harness does not render `TwakeApp.router`: replace the screens
        // the way its navigation would.
        final location = TwakeApp.router.routeInformationProvider;
        void replaceScreens() {
          if (location.value.uri.path.startsWith('/home')) {
            unawaited(navigator.pushAndRemoveUntil(entering, (r) => r.isFirst));
          }
        }

        location.addListener(replaceScreens);
        addTearDown(() => location.removeListener(replaceScreens));

        last.onLoginStateChanged.add(LoginState.loggedOut);
        await _pumpUntil(
          harness,
          () => TwakeApp.router.routeInformationProvider.value.uri.path
              .startsWith('/home'),
        );
        for (var i = 0; i < 5; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        whileEntering = harness.container.read(accountsProvider);
        await _pumpUntil(
          harness,
          () => harness.container.read(accountsProvider) is! Active,
          frame: const Duration(milliseconds: 100),
        );
        await _pumpUntil(harness, () => tom.clears > 0);
        await _pumpUntil(harness, () => false);
      });

      expect(tom.clears, 1);
      expect(whileEntering, isA<Active>());
      expect(entering.animation!.isCompleted, isTrue);
      expect(events, ['reader disposed', 'client dropped']);
      expect(locationsWhenDropped, [startsWith('/home')]);
      expect(harness.container.read(accountsProvider), isA<LastLoggedOut>());
    });

    for (final (lifecycle, reported) in [
      (AppLifecycleState.resumed, true),
      (AppLifecycleState.paused, false),
    ]) {
      testWidgets('the last logout stops waiting for the screens behind login '
          'after a while (${lifecycle.name})', (tester) async {
        final last = _BootClient('a', userID: '@a:s');
        final reports = <String>[];
        final harness = _handoverHarness(tester, [
          last,
        ], report: (error, stackTrace, what) => reports.add(what));
        final endless = PageRouteBuilder<void>(
          transitionDuration: const Duration(hours: 1),
          pageBuilder: (_, _, _) => const SizedBox(),
        );

        await harness.run(() async {
          await _recordedSwitch(harness);
          unawaited(TwakeApp.routerKey.currentState!.push(endless));
          tester.binding.handleAppLifecycleStateChanged(lifecycle);
          addTearDown(
            () => tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            ),
          );

          last.onLoginStateChanged.add(LoginState.loggedOut);
          await _pumpUntil(
            harness,
            () => TwakeApp.router.routeInformationProvider.value.uri.path
                .startsWith('/home'),
          );
          await tester.pump(const Duration(milliseconds: 1900));
          expect(harness.container.read(accountsProvider), isA<Active>());
          await tester.pump(const Duration(milliseconds: 200));
          await _pumpUntil(
            harness,
            () => harness.container.read(accountsProvider) is! Active,
          );
        });

        expect(endless.animation!.isCompleted, isFalse);
        expect(harness.container.read(accountsProvider), isA<LastLoggedOut>());
        expect(
          reports.contains(
            'MatrixState: screens behind login still mounted at the last '
            'logout',
          ),
          reported,
        );
      });
    }
  });

  testWidgets('a login during the wait of the last logout removes the account '
      'that logged out and keeps the ToM data', (tester) async {
    final last = _BootClient('a', userID: '@a:s');
    final tom = _CountingToMDatabase();
    getIt.registerSingleton<HiveCollectionToMDatabase>(tom);
    final harness = _handoverHarness(tester, [last]);
    final endless = PageRouteBuilder<void>(
      transitionDuration: const Duration(hours: 1),
      pageBuilder: (_, _, _) => const SizedBox(),
    );

    await harness.run(() async {
      await _recordedSwitch(harness);
      unawaited(TwakeApp.routerKey.currentState!.push(endless));

      last.onLoginStateChanged.add(LoginState.loggedOut);
      await _pumpUntil(
        harness,
        () => TwakeApp.router.routeInformationProvider.value.uri.path
            .startsWith('/home'),
      );
      harness.container
          .read(accountClientRegistryProvider)
          .add(_BootClient('b', userID: '@b:s'));
      await harness.tester.runAsync(
        () => harness.container
            .read(accountsProvider.notifier)
            .addAccount(const AccountId('b')),
      );
      await _pumpUntil(
        harness,
        () => false,
        frame: const Duration(milliseconds: 500),
      );
    });

    final accounts = harness.container.read(accountsProvider);
    expect(accounts, isA<Active>());
    expect(accounts.accounts.map((a) => a.id), ['b']);
    expect((accounts as Active).activeId, 'b');
    expect(tom.clears, 0);
  });

  testWidgets('after a login during the wait of the last logout, a session '
      'the server ends is announced again', (tester) async {
    final last = _BootClient('a', userID: '@a:s');
    final kept = _BootClient('b', userID: '@b:s');
    final ended = _BootClient('c', userID: '@c:s');
    getIt.registerSingleton<HiveCollectionToMDatabase>(_CountingToMDatabase());
    final harness = _handoverHarness(tester, [last]);
    final endless = PageRouteBuilder<void>(
      transitionDuration: const Duration(hours: 1),
      pageBuilder: (_, _, _) => const SizedBox(),
    );
    Future<void> logIn(_BootClient client) async {
      harness.container.read(accountClientRegistryProvider).add(client);
      await harness.tester.runAsync(() async {
        await harness.container
            .read(accountsProvider.notifier)
            .addAccount(AccountId(client.clientName));
        await harness.matrix.loginHost.registerSubscriptions(
          AccountId(client.clientName),
        );
      });
    }

    await harness.run(() async {
      await _recordedSwitch(harness);
      unawaited(TwakeApp.routerKey.currentState!.push(endless));
      last.onLoginStateChanged.add(LoginState.loggedOut);
      await _pumpUntil(
        harness,
        () => TwakeApp.router.routeInformationProvider.value.uri.path
            .startsWith('/home'),
      );
      await logIn(kept);
      await _pumpUntil(
        harness,
        () => false,
        frame: const Duration(milliseconds: 500),
      );

      await logIn(ended);
      ended.onSessionCleared.add(SessionClearReason.unknownToken);
      await _logoutAndWait(
        harness,
        ended,
        () => find.textContaining('has ended').evaluate().isNotEmpty,
      );
      expect(find.textContaining('has ended on the server'), findsOneWidget);
      await harness.unmount();
    });
  });

  testWidgets('logging in again during the deletion of the downloaded files '
      'keeps the ToM data', (tester) async {
    final last = _BootClient('a', userID: '@a:s');
    final tom = _CountingToMDatabase();
    getIt.registerSingleton<HiveCollectionToMDatabase>(tom);
    final harness = _handoverHarness(tester, [last]);
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final deletionStarted = Completer<void>();
    final release = Completer<void>();
    final tempDir = Directory.systemTemp.createTempSync('logout_tom');
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    await harness.run(() async {
      await _recordedSwitch(harness);
      messenger.setMockMethodCallHandler(channel, (_) async {
        if (!deletionStarted.isCompleted) deletionStarted.complete();
        await release.future;
        return tempDir.path;
      });
      await _logoutAndWait(harness, last, () => deletionStarted.isCompleted);
      harness.container
          .read(accountClientRegistryProvider)
          .add(_BootClient('a', userID: '@a:s'));
      await harness.tester.runAsync(
        () => harness.container
            .read(accountsProvider.notifier)
            .addAccount(const AccountId('a')),
      );
      release.complete();
      await _pumpUntil(harness, () => false);
    });

    expect(harness.container.read(accountsProvider), isA<Active>());
    expect(tom.clears, 0);
  });

  group('the login host of MatrixState', () {
    testWidgets('removing an account of a rolled-back login keeps the screen', (
      tester,
    ) async {
      final hand = _activeAndNext(tester);

      late _RecordingEffects effects;
      late Uri location;
      await hand.harness.run(() async {
        final recorded = await _recordedSwitch(hand.harness);
        effects = recorded.effects;
        location = TwakeApp.router.routeInformationProvider.value.uri;
        // The removal awaits the store. Awaiting it inside `runAsync` pauses
        // the test binding, so the store future never runs. The logout tests
        // start the work in the test zone and only poll from `runAsync`.
        unawaited(
          hand.harness.matrix.loginHost.removeAccount(const AccountId('a')),
        );
        await hand.harness.settle();
        await tester.runAsync(
          () => _until(() => recorded.coordinator.isAppliedTo(hand.next)),
        );
        await hand.harness.unmount();
      });

      // The replacement is active, and the login screen is not sent away:
      // `removeAccount` asks for the hand-over with `navigate: false`.
      _expectActive(hand.harness, hand.next, effects, 'b');
      expect(TwakeApp.router.routeInformationProvider.value.uri, location);
    });

    testWidgets('federation set-up goes through the login configuration '
        'persister', (tester) async {
      final client = _BootClient('a', userID: '@a:s');
      final federation = _RecordingFederation();
      final harness = _Harness(
        tester,
        [client],
        tomFromGetIt: false,
        overrides: [
          tomConfigurationsRepositoryProvider.overrideWithValue(_UnusedTom()),
          federationConfigurationsRepositoryProvider.overrideWithValue(
            federation,
          ),
        ],
      );

      await harness.run(() async {
        await harness.mount();
        harness.matrix.loginHomeserverSummary = _summaryWithFederation();
        await harness.matrix.loginHost.setUpFederation(
          client,
          harness.matrix.loginHomeserverSummary,
        );
      });

      expect(federation.saved, ['@a:s']);
    });

    testWidgets('a login without its own summary saves no federation of the '
        'active account', (tester) async {
      final client = _BootClient('a', userID: '@a:s');
      final federation = _RecordingFederation();
      final harness = _Harness(
        tester,
        [client],
        tomFromGetIt: false,
        overrides: [
          tomConfigurationsRepositoryProvider.overrideWithValue(_UnusedTom()),
          federationConfigurationsRepositoryProvider.overrideWithValue(
            federation,
          ),
        ],
      );

      await harness.run(() async {
        await harness.mount();
        harness.matrix.loginHomeserverSummary = _summaryWithFederation();
        await harness.matrix.loginHost.setUpFederation(client, null);
      });

      expect(federation.saved, isEmpty);
    });

    testWidgets('retrying the pending removals retries the logout removals '
        'and the candidate discards', (tester) async {
      final logout = _CountingRemovals();
      final candidate = _CountingRemovals();
      final harness = _Harness(
        tester,
        [_BootClient('a', userID: '@a:s')],
        overrides: [
          logoutRemovalsProvider.overrideWith((ref) {
            ref.onDispose(logout.dispose);
            return logout;
          }),
          candidateRemovalsProvider.overrideWith((ref) {
            ref.onDispose(candidate.dispose);
            return candidate;
          }),
        ],
      );

      await harness.run(() async {
        await harness.mount();
        await harness.matrix.loginHost.retryPendingRemovals();
      });

      expect(logout.retryAlls, 1);
      expect(candidate.retryAlls, 1);
    });

    testWidgets('a login session that outlives the widget still reads the '
        'accounts', (tester) async {
      final harness = _Harness(tester, [_BootClient('a', userID: '@a:s')]);
      late LoginHost host;

      await harness.run(() async {
        await harness.mount();
        host = harness.matrix.loginHost;
        await harness.unmount();
      });

      expect(host.isStored(const AccountId('a')), isTrue);
      expect(host.isLoggedIn(const AccountId('a')), isTrue);
    });

    testWidgets('a last logout the accounts refuse reaches the caller', (
      tester,
    ) async {
      final harness = _Harness(tester, [_BootClient('a', userID: '@a:s')]);

      await harness.run(() async {
        await harness.mount();
        final host = harness.matrix.loginHost;
        await host.logoutLast();
        // The state is now `LastLoggedOut`: a second one is refused, and the
        // refusal has to come back to the session that asked, not be lost.
        await expectLater(
          host.logoutLast(),
          throwsA(isA<InvalidAccountTransitionException>()),
        );
      });
    });

    // A session step that fails is caught by the session, but what it does in
    // its `catch` (report) and the arguments it builds before its `try` (the
    // active client) must not need the widget.
    testWidgets('after the widget is gone the host still answers what a '
        'session asks outside of a try', (tester) async {
      final reports = <String>[];
      final client = _BootClient('a', userID: '@a:s');
      final harness = _Harness(
        tester,
        [client],
        overrides: [
          reportFailureProvider.overrideWithValue(
            (error, stackTrace, what) => reports.add(what),
          ),
        ],
      );
      late LoginHost host;

      await harness.run(() async {
        await harness.mount();
        host = harness.matrix.loginHost;
        await harness.unmount();
      });

      expect(host.activeClient, same(client));
      expect(host.activeClientName, 'a');
      expect(host.clientByName(const AccountId('a')), same(client));
      host.report(StateError('x'), StackTrace.empty, 'step');
      // The boot of the widget may report its own failures too, and when it
      // does depends on timing: only the report of the host matters here.
      expect(reports, contains('MatrixState: login: step'));
      host.emit(
        ClientLoginStateEvent(
          client: client,
          loginState: LoginState.loggedOut,
          multipleAccountLoginType: MultipleAccountLoginType.loginFailed,
          error: StateError('x'),
        ),
      );
    });
  });

  // Review of #3732 (jbrnzl): the client keeps the rooms the user left
  // (sync with includeLeave), with their unread counts; the room list hides
  // them, so must the Dock.
  testWidgets('the Dock badge leaves out the rooms the user is no longer in', (
    tester,
  ) async {
    final client = _RoomsBootClient('a', userID: '@a:s');
    client.rooms = [
      Room(id: '!joined:s', client: client, notificationCount: 2),
      Room(
        id: '!left:s',
        client: client,
        membership: Membership.leave,
        notificationCount: 3,
      ),
      Room(
        id: '!banned:s',
        client: client,
        membership: Membership.ban,
        notificationCount: 4,
      ),
    ];
    final shown = <int>[];
    FlutterAppBadger.setMocks(
      updateBadgeCount: (count) async => shown.add(count),
      removeBadge: () async => shown.add(0),
    );
    addTearDown(FlutterAppBadger.clearMocks);
    final harness = _Harness(tester, [client]);

    await harness.run(() async {
      await harness.mount();
      await harness.settle();
      client.onSync.add(SyncUpdate(nextBatch: 'next'));
      await harness.settle();
    });

    expect(shown, isNotEmpty, reason: 'the Dock badge was never set');
    expect(shown.last, 2);
  }, skip: !Platform.isMacOS);
}
