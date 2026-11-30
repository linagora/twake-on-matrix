import 'dart:async';

import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/device_settings/change_device_name_dialog.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:twake_chat/generated/l10n/app_localizations.dart';

import 'package:matrix/encryption/utils/key_verification.dart';
import 'package:matrix/matrix.dart';

import 'package:twake_chat/pages/device_settings/device_settings_state.dart';
import 'package:twake_chat/pages/device_settings/device_settings_controller.dart';
import 'package:twake_chat/pages/key_verification/key_verification_dialog.dart';
import 'package:twake_chat/presentation/enum/key_verification/key_verification_code_enum.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/device_extension.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:twake_chat/widgets/layouts/max_width_body.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'user_device_list_item.dart';

class DevicesSettings extends ConsumerStatefulWidget {
  const DevicesSettings({super.key});

  @override
  ConsumerState<DevicesSettings> createState() => _DevicesSettingsState();
}

class _DevicesSettingsState extends ConsumerState<DevicesSettings> {
  late final Future<void> _loadDevicesFuture;

  @override
  void initState() {
    super.initState();
    _loadDevicesFuture = _loadDevices();
  }

  Future<void> _loadDevices() async {
    final client = ref.read(matrixClientProvider);
    final notifier = ref.read(devicesSettingsControllerProvider.notifier);
    await notifier.loadUserDevices();
    unawaited(notifier.syncDeviceKeys(client));
  }

  @override
  Widget build(BuildContext context) {
    final client = ref.watch(activeMatrixClientProvider);
    if (client == null) return const SizedBox.shrink();
    final notifier = ref.read(devicesSettingsControllerProvider.notifier);

    return Scaffold(
      backgroundColor: LinagoraSysColors.material().onPrimary,
      appBar: TwakeAppBar(
        context: context,
        title: L10n.of(context)!.deviceKeys,
        centerTitle: true,
        withDivider: true,
        leading: getIt.get<ResponsiveUtils>().isMobile(context)
            ? Padding(
                padding: TwakeAppBarStyle.leadingIconPadding,
                child: IconButton(
                  tooltip: L10n.of(context)!.back,
                  icon: const Icon(Icons.arrow_back_ios),
                  onPressed: () => context.pop(),
                  iconSize: TwakeAppBarStyle.leadingIconSize,
                ),
              )
            : const SizedBox.shrink(),
      ),
      body: FutureBuilder<void>(
        future: _loadDevicesFuture,
        builder: (BuildContext context, snapshot) {
          final state = ref.watch(devicesSettingsControllerProvider);
          if (snapshot.hasError || state is DevicesSettingsError) {
            return MaxWidthBody(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.error_outlined),
                    Text(
                      state is DevicesSettingsError
                          ? state.exception.cause.toString()
                          : snapshot.error.toString(),
                    ),
                  ],
                ),
              ),
            );
          }
          if (snapshot.connectionState != ConnectionState.done ||
              state is DevicesSettingsInitial) {
            return const MaxWidthBody(
              child: Center(
                child: CircularProgressIndicator.adaptive(strokeWidth: 2),
              ),
            );
          }
          final isMobile = getIt.get<ResponsiveUtils>().isMobile(context);
          return Column(
            children: [
              if (notifier.showVerificationBanner(client))
                LinagoraBanner(
                  message: L10n.of(
                    context,
                  )!.deviceVerificationWarningOnSettingsScreen,
                ),
              Expanded(
                child: Container(
                  color: isMobile
                      ? null
                      : LinagoraSysColors.material().surfaceVariant,
                  padding: isMobile
                      ? EdgeInsets.zero
                      : const EdgeInsets.all(24),
                  child: MaxWidthBody(
                    child: isMobile
                        ? const _DevicesList()
                        : Container(
                            decoration: BoxDecoration(
                              color: LinagoraSysColors.material().onPrimary,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            padding: const EdgeInsets.all(16),
                            child: const _DevicesList(),
                          ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DevicesList extends ConsumerWidget {
  const _DevicesList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(matrixClientProvider);
    final notifier = ref.read(devicesSettingsControllerProvider.notifier);
    final state = ref.watch(devicesSettingsControllerProvider);
    final thisDevice = notifier.thisDevice(client);
    final notThisDevice = notifier.notThisDevice(client);
    final errorDeletingDevices = switch (state) {
      DevicesSettingsDeleteDevicesError(:final message) => message,
      _ => null,
    };
    final loadingDeletingDevices = state is DevicesSettingsDeletingDevices;
    final isMobile = getIt.get<ResponsiveUtils>().isMobile(context);

    return ListView.builder(
      itemCount: notThisDevice.length + 1,
      itemBuilder: (BuildContext context, int i) {
        if (i == 0) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (thisDevice != null)
                UserDeviceListItem(
                  thisDevice,
                  rename: (d) =>
                      renameDeviceAction(context, client, notifier, d),
                  verify: (d) =>
                      verifyDeviceAction(context, client, notifier, d),
                ),
              Padding(
                padding: EdgeInsets.only(
                  left: isMobile
                      ? LinagoraSpacing.base * 5
                      : LinagoraSpacing.base * 2,
                ),
                child: Divider(
                  height: 1,
                  thickness: LinagoraDividerStyle.material().thickness,
                  color: LinagoraDividerStyle.material().color,
                ),
              ),
              if (notThisDevice.isNotEmpty)
                ListTile(
                  title: Text(
                    errorDeletingDevices ??
                        L10n.of(context)!.removeAllOtherDevices,
                    style: Theme.of(context)
                        .extension<LinagoraTextThemeExtension>()!
                        .bodyMedium2
                        .copyWith(color: LinagoraSysColors.material().error),
                  ),
                  onTap: loadingDeletingDevices
                      ? null
                      : () => removeDevicesAction(
                          context,
                          client,
                          notifier,
                          notThisDevice,
                          removeAll: true,
                        ),
                )
              else
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(L10n.of(context)!.noOtherDevicesFound),
                  ),
                ),
              Padding(
                padding: EdgeInsets.only(
                  left: isMobile
                      ? LinagoraSpacing.base * 5
                      : LinagoraSpacing.base * 2,
                ),
                child: Divider(
                  height: 1,
                  thickness: LinagoraDividerStyle.material().thickness,
                  color: LinagoraDividerStyle.material().color,
                ),
              ),
            ],
          );
        }
        i--;
        final device = notThisDevice[i];
        return UserDeviceListItem(
          device,
          rename: (d) => renameDeviceAction(context, client, notifier, d),
          remove: (d) => removeDevicesAction(context, client, notifier, [d]),
          verify: (d) => verifyDeviceAction(context, client, notifier, d),
          showDivider: isMobile,
        );
      },
    );
  }
}

Future<void> removeDevicesAction(
  BuildContext context,
  Client client,
  DevicesSettingsController notifier,
  List<Device> devices, {
  bool removeAll = false,
}) async {
  final l10n = L10n.of(context)!;
  final confirmResult = await showConfirmAlertDialog(
    useRootNavigator: true,
    context: context,
    title: removeAll
        ? l10n.removeAllOtherDevicesConfirmationTitle
        : l10n.removeDeviceConfirmationTitle,
    message: removeAll
        ? l10n.removeAllOtherDevicesConfirmationDescription
        : l10n.removeDeviceConfirmationDescription,
    okLabel: l10n.remove,
    cancelLabel: l10n.cancel,
    okLabelButtonColor: LinagoraSysColors.material().error,
    okTextColor: LinagoraSysColors.material().onError,
    showCloseButton: PlatformInfos.isDesktop,
  );
  if (confirmResult != ConfirmResult.ok || !context.mounted) {
    return;
  }
  final deviceIds = devices.map((d) => d.deviceId).toList();

  try {
    notifier.setLoadingDeletingDevices(true);
    notifier.setErrorDeletingDevices(null);
    await client.uiaRequestBackground(
      (auth) => client.deleteDevices(deviceIds, auth: auth),
    );
    notifier.removeDevicesFromState(deviceIds);
  } catch (e, s) {
    Logs().v('Error while deleting devices', e, s);
    notifier.setErrorDeletingDevices(e.toString());
  } finally {
    notifier.setLoadingDeletingDevices(false);
  }
}

Future<void> renameDeviceAction(
  BuildContext context,
  Client client,
  DevicesSettingsController notifier,
  Device device,
) async {
  await ChangeDeviceNameDialog.show(
    context,
    initialName: device.displayname,
    onSave: (name) => notifier.renameDevice(
      client: client,
      deviceId: device.deviceId,
      displayName: name,
    ),
  );
}

Future<void> verifyDeviceAction(
  BuildContext context,
  Client client,
  DevicesSettingsController notifier,
  Device device,
) async {
  // Keep a handle so a dismissed loading dialog cannot orphan the request.
  final verificationFuture = _startDeviceVerification(client, device);
  // Block the list while the request is set up so Verify can't be re-tapped.
  final result = await TwakeDialog.showFutureLoadingDialogFullScreen(
    future: () => verificationFuture,
  );
  final req = result.result;
  if (req == null) {
    // A null result without an error means the device has no device keys.
    if (result.error == null && context.mounted) {
      TwakeSnackBar.show(context, L10n.of(context)!.deviceHasNoEncryptionKeys);
    }
    // System back (or other pop) can dismiss while startVerification is still
    // in flight; cancel when it completes so KeyVerification is not orphaned.
    unawaited(
      verificationFuture.then(
        (pending) => pending?.cancel(KeyVerificationCodeEnum.user.code),
        onError: (_, __) {},
      ),
    );
    return;
  }
  // Refresh only on a terminal state; a plain dialog close (cancel) is not one.
  req.onUpdate = () {
    if ({
      KeyVerificationState.error,
      KeyVerificationState.done,
    }.contains(req.state)) {
      notifier.refreshDeviceKeys();
    }
  };
  await KeyVerificationDialog(request: req).show(context);
}

/// Null when the device has no device keys, even after refreshing them: keys
/// missing locally may only be outdated, not absent on the server.
Future<KeyVerification?> _startDeviceVerification(
  Client client,
  Device device,
) async {
  DeviceKeys? lookUpKeys() =>
      client.userDeviceKeys[client.userID]?.deviceKeys[device.deviceId];
  var deviceKeys = lookUpKeys();
  if (deviceKeys == null) {
    await client.updateUserDeviceKeys();
    deviceKeys = lookUpKeys();
  }
  return deviceKeys?.startVerification();
}
