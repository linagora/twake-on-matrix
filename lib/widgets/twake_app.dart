import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:twake_chat/config/go_routes/router_navigation_notification.dart';
import 'package:twake_chat/config/localizations/localization_service.dart';
import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/call/incoming/incoming_call_host.dart';
import 'package:twake_chat/pages/call/mini/mini_call_host.dart';
import 'package:twake_chat/utils/custom_scroll_behaviour.dart';
import 'package:twake_drive_picker/ui.dart' show DrivePickerLocalizations;
import 'package:twake_chat/utils/navigator_built_observer.dart';
import 'package:twake_chat/utils/network_connection_service.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_save_notices.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/text_size/chosen_text_size.dart';
import 'package:twake_chat/widgets/twake_app_lock.dart';
import 'package:twake_chat/widgets/force_update_gate.dart';
import 'package:twake_chat/widgets/navigation_buttons_safe_area.dart';
import 'package:twake_chat/widgets/theme_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_localized_locales/flutter_localized_locales.dart';
import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';

import 'matrix.dart';

class TwakeApp extends StatefulWidget {
  final Widget? testWidget;
  final bool appLockEnabled;
  final ThemeMode? initialThemeMode;
  static GlobalKey<NavigatorState> routerKey = GlobalKey<NavigatorState>();
  static final callNavigatorKey = GlobalKey<NavigatorState>();
  static final callNavigatorBuilt = NavigatorBuiltObserver();

  const TwakeApp({
    super.key,
    this.testWidget,
    this.appLockEnabled = false,
    this.initialThemeMode,
  });

  /// getInitialLink may rereturn the value multiple times if this view is
  /// opened multiple times for example if the user logs out after they logged
  /// in with qr code or magic link.
  static bool gotInitialLink = false;

  // Router must be outside of build method so that hot reload does not reset
  // the current path.
  static final GoRouter router = GoRouter(
    routes: $appRoutes,
    debugLogDiagnostics: true,
    navigatorKey: routerKey,
    onException: (context, state, router) {
      Logs().wtf('GoRouter exception:', state.error);
      return router.go('/error');
    },
  );

  static bool isCurrentPageIsInRooms() =>
      router.routeInformationProvider.value.uri.path.startsWith('/rooms/');

  static bool isCurrentPageIsNotRooms() =>
      !router.routeInformationProvider.value.uri.path.startsWith('/rooms');

  @override
  TwakeAppState createState() => TwakeAppState();
}

class TwakeAppState extends State<TwakeApp> {
  final networkConnectionService = getIt.get<NetworkConnectionService>();

  @override
  void initState() {
    super.initState();
    networkConnectionService.onInit();
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      LocalizationService.currentLocale.value =
          await LocalizationService.getLocaleFromLanguage(context: context);
    });
  }

  @override
  void dispose() {
    networkConnectionService.onDispose();
    super.dispose();
  }

  Widget _withNotices(Widget? child) => DriveSaveNotices(
    navigatorKey: TwakeApp.routerKey,
    child: ForceUpdateGate(child: NavigationButtonsSafeArea(child: child)),
  );

  @override
  Widget build(BuildContext context) {
    return ThemeBuilder(
      initialThemeMode: widget.initialThemeMode,
      builder: (context, themeMode) => ValueListenableBuilder(
        valueListenable: LocalizationService.currentLocale,
        builder: (context, local, _) {
          final themes = TwakeThemes.buildThemes(context);
          return MaterialApp.router(
            restorationScopeId: 'Twake',
            title: AppConfig.applicationName,
            debugShowCheckedModeBanner: false,
            themeMode: themeMode,
            theme: themes.light,
            darkTheme: themes.dark,
            scrollBehavior: CustomScrollBehavior(),
            localizationsDelegates: const [
              LocaleNamesLocalizationsDelegate(),
              L10n.delegate,
              DrivePickerLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: LocalizationService.supportedLocales,
            locale: local,
            localeResolutionCallback: (deviceLocale, supportedLocales) {
              for (final locale in supportedLocales) {
                if (locale.languageCode == deviceLocale?.languageCode) {
                  return deviceLocale;
                }
              }
              return supportedLocales.first;
            },
            routerConfig: TwakeApp.router,
            onNavigationNotification: TwakeApp.router.onNavigationNotification,
            builder: (context, child) {
              final app = _withNotices(child);
              return ChosenTextSize(
                child: Matrix(
                  child: MiniCallHost(
                    navigatorKey: TwakeApp.callNavigatorKey,
                    appNavigatorKey: TwakeApp.routerKey,
                    child: IncomingCallHost(
                      navigatorKey: TwakeApp.routerKey,
                      callNavigatorKey: TwakeApp.callNavigatorKey,
                      callObservers: [TwakeApp.callNavigatorBuilt],
                      backButtonDispatcher:
                          TwakeApp.router.backButtonDispatcher,
                      child: PlatformInfos.isMobile
                          ? TwakeAppLock(
                              dispatcher: TwakeApp.router.backButtonDispatcher,
                              initiallyEnabled: widget.appLockEnabled,
                              child: app,
                            )
                          : app,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
