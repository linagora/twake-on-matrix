import 'package:twake_chat/utils/secure_storage.dart';
import 'dart:async';

import 'package:collection/collection.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/setting_keys.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/providers/app_provider_container.dart';
import 'package:twake_chat/providers/archived_rooms_keeper_provider.dart';
import 'package:twake_chat/utils/client_manager.dart';
import 'package:twake_chat/utils/logging/init_matrix_logger.dart';
import 'package:twake_chat/utils/manager/legacy_settings_migration_manager.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/sentry_init.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twake_chat/widgets/high_contrast/chosen_high_contrast.dart';
import 'package:twake_chat/widgets/theme_builder.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_vodozemac/flutter_vodozemac.dart' as vod;
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:matrix/matrix.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:twake_chat/data/account/sources/account_boot_snapshot_source.dart';
import 'package:twake_chat/providers/account_boot_snapshot_provider.dart';
import 'package:twake_chat/providers/boot_clients_provider.dart';
import 'package:desktop_webview_window/desktop_webview_window.dart';
import 'package:twake_chat/providers/sso_token_vault_provider.dart';
import 'package:twake_chat/utils/famedlysdk_store.dart';

import 'utils/background_push.dart';
import 'widgets/twake_app.dart';

void main([List<String> args = const []]) async {
  // The SSO webview of Windows and Linux draws its title bar with a second
  // engine that runs this main(): it must show the title bar, not the app.
  if (runWebViewTitleBarWidget(args)) return;
  await runZonedGuarded(
    initializeApp,
    (error, stackTrace) => Logs().wtf('Error in main', error, stackTrace),
  );
}

Future<void> initializeApp() async {
  // Our background push shared isolate accesses flutter-internal things very early in the startup proccess
  // To make sure that the parts of flutter needed are started up already, we need to ensure that the
  // widget bindings are initialized already.
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  initMatrixLogger();
  MediaKit.ensureInitialized();
  _enableAndroidPhotoPicker();
  await vod.init();
  if (PlatformInfos.isMobile) {
    databaseFactory = databaseFactoryFfi;
  }
  GoRouter.optionURLReflectsImperativeAPIs = true;
  if (PlatformInfos.isLinux) {
    Hive.init((await getApplicationSupportDirectory()).path);
  } else {
    await Hive.initFlutter();
  }

  GetItInitializer().setUp();

  Logs().nativeColors = !PlatformInfos.isIOS;
  // The migration only moves setting keys; getClients reads the client names
  // and opens the databases, which it does not touch: they run together.
  final (_, clients) = await (
    LegacySettingsMigrationManager.migrateLegacySettingKeys(),
    ClientManager.getClients(),
  ).wait;
  // The account state is built from these: they are known before the
  // container is, so they are overridden when it is created.
  final bootSnapshot = await AccountBootSnapshotSource(Store()).read();
  final container = createAppProviderContainer(
    overrides: [
      bootClientsProvider.overrideWithValue(clients),
      bootAccountSnapshotProvider.overrideWithValue(bootSnapshot),
    ],
  );
  // The logout cleanup of the SSO tokens listens from the moment this is read:
  // a lazy read would leave the refresh token of an account that logs out
  // before it ever opens Drive.
  container.read(ssoTokenVaultProvider);
  container.read(archivedRoomsKeeperProvider);
  // Preload the first account that can be used; a logged-out client kept for
  // its pending removal is not one.
  final firstClient = ClientManager.loggedIn(clients).firstOrNull;

  // If the app starts in detached mode, we assume that it is in
  // background fetch mode for processing push notifications. This is
  // currently only supported on Android.
  if (PlatformInfos.isAndroid &&
      AppLifecycleState.detached == WidgetsBinding.instance.lifecycleState) {
    await serveBackgroundFetch(clients, firstClient, () => startGui(container));
    return;
  }

  // Started in foreground mode.
  Logs().i(
    '${AppConfig.applicationName} started in foreground mode. Rendering GUI...',
  );
  await startGui(container);
}

/// Opts the Android `image_picker` implementation into the modern, system
/// Android Photo Picker (`ACTION_PICK_IMAGES`) instead of the legacy
/// `ACTION_GET_CONTENT` document/SAF intent. Without this flag the chat media
/// button on Android opens the file-explorer-style picker rather than the
/// WhatsApp-like photo gallery. No-op on every other platform.
void _enableAndroidPhotoPicker() {
  if (!PlatformInfos.isAndroid) return;
  final imagePickerImplementation = ImagePickerPlatform.instance;
  if (imagePickerImplementation is ImagePickerAndroid) {
    imagePickerImplementation.useAndroidPhotoPicker = true;
  }
}

/// Fetch the pincode for the applock and start the flutter engine.
Future<void> startGui(ProviderContainer container) async {
  // Fetch the pin for the applock if existing for mobile applications.
  String? pin;
  if (PlatformInfos.isMobile) {
    try {
      pin = await secureStorage.read(key: SettingKeys.appLockKey);
    } catch (e, s) {
      Logs().d('Unable to read PIN from Secure storage', e, s);
    }
  }

  // Start rendering the Flutter app and wrap it in an Applock.
  // We do this only for mobile applications as we saw routing
  // problems on other platforms if we wrap it always.
  await sentryInit(
    runApp: runApp,
    app: UncontrolledProviderScope(
      container: container,
      child: ChosenHighContrast(
        child: TwakeApp(
          appLockEnabled: pin?.isNotEmpty ?? false,
          initialThemeMode: ThemeBuilder.storedThemeMode(
            await SharedPreferences.getInstance(),
          ),
        ),
      ),
    ),
  );
}

/// Serves push without a GUI (Android background fetch). The GUI starts once
/// the app is no longer detached.
@visibleForTesting
Future<void> serveBackgroundFetch(
  List<Client> clients,
  Client? firstClient,
  Future<void> Function() startGui,
) async {
  // Registered before the rooms load: a resume during the load must not be
  // missed, the binding does not replay it.
  WidgetsBinding.instance.addObserver(
    AppStarter(clients, startGui)..stopBackgroundSync(),
  );
  Logs().i(
    '${AppConfig.applicationName} started in background-fetch mode. No GUI will be created unless the app is no longer detached.',
  );
  // In the background fetch mode we do not want to waste ressources with
  // starting the Flutter engine but process incoming push notifications.
  if (firstClient == null) {
    Logs().w('No logged-in client to serve push in background-fetch mode.');
    return;
  }
  // The foreground app reads its rooms when it needs them: a push served
  // without a GUI needs them now.
  await firstClient.roomsLoading;
  await firstClient.accountDataLoading;
  BackgroundPush.clientOnly(firstClient);
}

/// Watches the lifecycle changes to start the application when it
/// is no longer detached.
class AppStarter with WidgetsBindingObserver {
  final List<Client> clients;
  final Future<void> Function() startGui;
  bool guiStarted = false;

  AppStarter(this.clients, this.startGui);

  /// Stops the sync loop that `Client.init` started: without a GUI nothing
  /// else stops it. A push still fetches its event by id and, for a missing
  /// room key, syncs until the key arrives or the wait ends, as for a paused
  /// app.
  void stopBackgroundSync() {
    for (final client in clients) {
      client.backgroundSync = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (guiStarted) return;
    if (state == AppLifecycleState.detached) return;

    Logs().i(
      '${AppConfig.applicationName} switches from the detached background-fetch mode to ${state.name} mode. Rendering GUI...',
    );
    // MatrixState sets the sync only on the lifecycle changes it sees once it
    // exists, so it misses this one: turn the sync back on here, by its rule.
    // From detached the binding replays every step (resumed first) up to the
    // new state, so read the state it settles on.
    scheduleMicrotask(() {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
        return;
      }
      for (final client in clients) {
        client.backgroundSync = true;
      }
    });
    unawaited(startGui());
    // We must make sure that the GUI is only started once.
    guiStarted = true;
  }
}
