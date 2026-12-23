import 'dart:async';

import 'package:twake_chat/config/app_config.dart';

import 'package:twake_chat/domain/chat_backup/usecases/back_up_room_keys_usecase.provider.dart';
import 'package:twake_chat/domain/model/extensions/common_settings/common_settings_extensions.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/domain/profile/entities/account_profile.dart';
import 'package:twake_chat/event/twake_inapp_event_types.dart';
import 'package:twake_chat/pages/bootstrap/bootstrap_dialog.dart';
import 'package:twake_chat/pages/call/call_controller.dart';
import 'package:twake_chat/presentation/mixins/connect_page_mixin.dart';
import 'package:twake_chat/presentation/enum/settings/settings_enum.dart';
import 'package:twake_chat/presentation/extensions/client_extension.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/client_logout.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/url_launcher.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/key_backup_failed_dialog.dart';
import 'package:twake_chat/pages/settings_dashboard/settings/settings_state_providers.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/providers/push_removals_controller.dart';
import 'package:twake_chat/providers/report_failure_provider.dart';
import 'package:twake_chat/providers/sso_logout_url_provider.dart';
import 'package:twake_chat/providers/twake_supported_provider.dart';

import 'package:adaptive_dialog/adaptive_dialog.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

import 'package:twake_chat/config/go_routes/app_routes.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

import 'settings_view.dart';

class Settings extends ConsumerStatefulWidget {
  final Widget? bottomNavigationBar;

  const Settings({super.key, this.bottomNavigationBar});

  @override
  SettingsController createState() => SettingsController();
}

class SettingsController extends ConsumerState<Settings> with ConnectPageMixin {
  static String generateEmailSubject(String? matrixId) =>
      'Request for Deletion of Twake Chat Account${matrixId != null ? ' - $matrixId' : ''}';

  /// One per account seen while the screen is mounted: an upload that ends
  /// after a switch still reaches the account it belongs to.
  final _uploadSubscriptions = <Client, StreamSubscription>{};

  final List<SettingEnum> getListSettingItem = [
    SettingEnum.chatSettings,
    SettingEnum.personalization,
    SettingEnum.privacyAndSecurity,
    SettingEnum.notificationAndSounds,
    SettingEnum.chatFolders,
    SettingEnum.archive,
    SettingEnum.appLanguage,
    SettingEnum.devices,
    if (PlatformInfos.isMobile) SettingEnum.dataAndStorage,
    SettingEnum.help,
    SettingEnum.about,
    SettingEnum.logout,
    if (PlatformInfos.isMobile) SettingEnum.deleteAccount,
  ];

  final ValueNotifier<SettingEnum?> optionsSelectNotifier = ValueNotifier(null);

  /// How long the backup row waits for the check before it shows the switch
  /// again.
  static const backupCheckTimeout = ChatBackupStateController.checkTimeout;

  MatrixState get matrix => Matrix.of(context);

  bool optionSelected(SettingEnum settingEnum) =>
      settingEnum == optionsSelectNotifier.value;

  void logoutAction() async {
    final client = ref.read(activeMatrixClientProvider);
    final twakeContext = TwakeApp.routerKey.currentContext;
    if (twakeContext == null) {
      Logs().e('SettingsController()::logoutAction - Twake context is null');
    }
    if (await showConfirmAlertDialog(
          useRootNavigator: false,
          context: twakeContext!,
          title: L10n.of(context)!.areYouSureYouWantToLogout,
          message: L10n.of(context)!.logoutDialogWarning,
          okLabel: L10n.of(context)!.logout,
          cancelLabel: L10n.of(context)!.cancel,
        ) ==
        ConfirmResult.cancel) {
      return;
    }

    if (!mounted || ref.read(activeMatrixClientProvider) != client) return;
    if (!await _backUpRoomKeys() || !mounted) return;
    if (ref.read(activeMatrixClientProvider) != client) return;

    if (PlatformInfos.isMobile) {
      await _logoutActionsOnMobile();
    } else {
      await _logoutActions();
    }
  }

  Future<bool> _backUpRoomKeys() async {
    final backUp = ref.read(backUpRoomKeysUseCaseProvider);
    final report = ref.read(reportFailureProvider);
    while (true) {
      final backup = await TwakeDialog.showFutureLoadingDialogFullScreen(
        future: () async {
          try {
            return await backUp.execute();
          } catch (e, s) {
            report(e, s, 'SettingsController()::_backUpRoomKeys - failed');
            return false;
          }
        },
      );
      if (backup.result == true) return true;
      if (!mounted) return false;
      final context = TwakeApp.routerKey.currentContext;
      if (context == null || !context.mounted) return false;
      switch (await showKeyBackupFailedDialog(context)) {
        case KeyBackupFailedChoice.retry:
          continue;
        case KeyBackupFailedChoice.signOutAnyway:
          return true;
        case KeyBackupFailedChoice.cancel:
          return false;
      }
    }
  }

  Future<void> _logoutActionsOnMobile() async {
    await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () => _prepareLogout('_logoutActionsOnMobile')(),
    );
  }

  /// Reads what the logout needs now: the screen may be gone when it runs or
  /// when a step fails.
  Future<void> Function() _prepareLogout(String action) {
    final report = ref.read(reportFailureProvider);
    final client = this.client;
    final twakeSupported = ref.read(twakeSupportedProvider);
    final pushRemovals = ref.read(pushRemovalsControllerProvider.notifier);
    final call = ref.read(callControllerProvider.notifier);
    return () async {
      try {
        await call.leaveAndWait();
        await pushRemovals.removeBeforeLogout(client);
        // Clearing the client also removes the recovery key
        // (`TwakeClient.clear`).
        await logoutAndCleanUp(client, twakeSupported: twakeSupported);
      } catch (e, s) {
        report(
          e,
          s,
          'SettingsController()::$action - logout step failed, local cleanup '
          'continues',
        );
      }
    };
  }

  Future<void> _logoutActions() async {
    final url = _ssoLogoutUrl();
    final logout = _prepareLogout('_logoutActions');
    final result = await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () async {
        final ssoLogoutUrl = await url;
        await logout();
        return ssoLogoutUrl;
      },
    );
    final ssoLogoutUrl = result.result;
    // The browser sign-out waits for the user: it must not keep the loading
    // dialog open over the welcome page.
    try {
      await tryLogoutSso(ssoLogoutUrl);
    } catch (e) {
      Logs().e('SettingsController()::_logoutActions - error: $e');
    }
  }

  /// Read before the logout, which changes the active account. A failure
  /// leaves the logout without the SSO sign-out.
  Future<String?> _ssoLogoutUrl() async {
    try {
      return await ref.read(ssoLogoutUrlProvider.future);
    } catch (e) {
      Logs().e('SettingsController()::_logoutActions - SSO logout URL: $e');
      return null;
    }
  }

  Client get client => ref.read(matrixClientProvider);

  void checkBootstrap() {
    // Also called after the bootstrap dialog, when the screen may be gone.
    if (!mounted) return;
    final userId = ref.read(activeUserIdProvider);
    if (userId == null) return;
    ref.read(chatBackupStateControllerProvider(userId).notifier).refresh();
  }

  void firstRunBootstrapAction([_]) async {
    final userId = ref.read(activeUserIdProvider);
    if (userId == null ||
        ref.read(chatBackupStateControllerProvider(userId)).value != true) {
      showOkAlertDialog(
        context: context,
        title: L10n.of(context)!.chatBackup,
        message: L10n.of(context)!.onlineKeyBackupEnabled,
        okLabel: L10n.of(context)!.close,
      );
      return;
    }
    await BootstrapDialog(client: client).show();
    checkBootstrap();
  }

  void goToSettingsProfile() async {
    optionsSelectNotifier.value = SettingEnum.profile;
    final result = await const ProfileRoute().push(context);
    if (result == null) {
      optionsSelectNotifier.value = null;
    }
  }

  void onClickToSettingsItem(SettingEnum settingEnum) async {
    optionsSelectNotifier.value = settingEnum;
    switch (settingEnum) {
      case SettingEnum.chatSettings:
        final result = await const ChatSettingsRoute().push(context);
        if (result == null) {
          optionsSelectNotifier.value = null;
        }
        break;
      case SettingEnum.personalization:
        final result = await const PersonalizationRoute().push(context);
        if (result == null) {
          optionsSelectNotifier.value = null;
        }
        break;
      case SettingEnum.privacyAndSecurity:
        final result = await const SecurityRoute().push(context);
        if (result == null) {
          optionsSelectNotifier.value = null;
        }
        break;
      case SettingEnum.notificationAndSounds:
        final result = await const NotificationsRoute().push(context);
        if (result == null) {
          optionsSelectNotifier.value = null;
        }
        break;
      case SettingEnum.chatFolders:
        final result = await const FoldersRoute().push(context);
        if (result == null) {
          optionsSelectNotifier.value = null;
        }
        break;
      case SettingEnum.archive:
        await const ArchiveRoute().push(context);
        optionsSelectNotifier.value = null;
        break;
      case SettingEnum.appLanguage:
        final result = await const AppLanguageRoute().push(context);
        if (result == null) {
          optionsSelectNotifier.value = null;
        }
        break;
      case SettingEnum.devices:
        final result = await const DevicesRoute().push(context);
        if (result == null) {
          optionsSelectNotifier.value = null;
        }
        break;
      case SettingEnum.dataAndStorage:
        final result = await const DataAndStorageRoute().push(context);
        if (result == null) {
          optionsSelectNotifier.value = null;
        }
        break;
      case SettingEnum.help:
        UrlLauncher(context, url: AppConfig.supportUrl).openUrlInAppBrowser();
        break;
      case SettingEnum.about:
        PlatformInfos.showAboutDialogFullScreen();
      case SettingEnum.logout:
        logoutAction();
        break;
      case SettingEnum.deleteAccount:
        final userId = client.userID;
        final commonSettingsInformation = matrix
            .loginHomeserverSummary
            ?.appTwakeInformation
            ?.commonSettingsInformation;
        final commonSettingsUrl = userId == null
            ? null
            : commonSettingsInformation?.completedApplicationUrl(userId);
        if (commonSettingsUrl != null) {
          launchUrl(Uri.parse(commonSettingsUrl), webOnlyWindowName: '_blank');
          return;
        }
        if (await showConfirmAlertDialog(
              useRootNavigator: false,
              context: context,
              title: L10n.of(context)!.areYouSureYouWantToDeleteAccount,
              message: L10n.of(context)!.deleteAccountMessage,
              okLabel: L10n.of(context)!.continueProcess,
              okLabelButtonColor: Colors.transparent,
              okTextColor: Theme.of(context).colorScheme.primary,
              cancelLabel: L10n.of(context)!.deleteLater,
              cancelLabelButtonColor: Theme.of(context).colorScheme.primary,
              cancelTextColor: Theme.of(context).colorScheme.onPrimary,
            ) ==
            ConfirmResult.cancel) {
          return;
        }

        final emailUri = Uri.parse(
          'mailto:${AppConfig.supportEmail}?subject=${Uri.encodeComponent(generateEmailSubject(userId))}',
        );
        if (await canLaunchUrl(emailUri)) {
          await launchUrl(emailUri);
        }

        break;
      default:
        break;
    }
  }

  void _listenToUploads(Client? source) {
    if (source == null) return;
    _uploadSubscriptions.putIfAbsent(
      source,
      () => source.onAccountData.stream.listen((event) {
        final userId = source.userID;
        if (userId == null ||
            event.type != TwakeInappEventTypes.uploadAvatarEvent) {
          return;
        }
        final profile = Profile.fromJson(event.content);
        ref
            .read(ownProfileControllerProvider(userId).notifier)
            .setUploaded(
              AccountProfile(
                userId: userId,
                displayName: profile.displayName,
                avatarUrl: profile.avatarUrl,
              ),
            );
      }),
    );
  }

  @override
  void initState() {
    ref.listenManual(
      activeMatrixClientProvider,
      (_, client) => _listenToUploads(client),
      fireImmediately: true,
    );
    // Back on the tab: the kept state shows at once, a refresh follows. The
    // first visit loads by itself.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final userId = ref.read(activeUserIdProvider);
      if (userId != null &&
          ref.read(ownProfileControllerProvider(userId)).hasValue) {
        ref.read(ownProfileControllerProvider(userId).notifier).refresh();
      }
      if (userId != null &&
          ref.read(chatBackupStateControllerProvider(userId)).hasValue) {
        checkBootstrap();
      }
    });
    super.initState();
  }

  @override
  void dispose() {
    for (final subscription in _uploadSubscriptions.values) {
      subscription.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = ref.watch(activeMatrixClientProvider);
    if (client == null) return const SizedBox.shrink();
    final mxid = client.mxid(context);
    return SettingsView(
      this,
      mxid: mxid,
      fallbackDisplayName: mxid.localpart ?? mxid,
      bottomNavigationBar: widget.bottomNavigationBar,
    );
  }
}
