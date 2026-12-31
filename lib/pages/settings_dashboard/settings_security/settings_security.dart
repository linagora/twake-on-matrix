import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/utils/secure_storage.dart';
import 'dart:async';
import 'dart:convert';

import 'package:twake_chat/domain/recovery/exceptions/recovery_words_exception.dart';
import 'package:twake_chat/domain/recovery/usecases/get_recovery_words_usecase.provider.dart';
import 'package:twake_chat/pages/bootstrap/bootstrap_dialog.dart';
import 'package:twake_chat/presentation/extensions/client_extension.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/beautify_string_extension.dart';
import 'package:twake_chat/utils/clipboard.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_file_extension.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';
import 'package:flutter/material.dart';

import 'package:adaptive_dialog/adaptive_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_app_lock/flutter_app_lock.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

import 'package:intl/intl.dart';
import 'package:matrix/matrix.dart';

import 'package:twake_chat/config/setting_keys.dart';
import 'settings_security_view.dart';

class SettingsSecurity extends ConsumerStatefulWidget {
  const SettingsSecurity({super.key});

  @override
  SettingsSecurityController createState() => SettingsSecurityController();
}

class SettingsSecurityController extends ConsumerState<SettingsSecurity> {
  StreamSubscription? ignoredUsersStreamSub;

  ValueNotifier<List<String>> ignoredUsersNotifier =
      ValueNotifier<List<String>>([]);

  Client get client => ref.read(matrixClientProvider);

  /// Future that fetches the recovery key, created once in [initState]
  /// and consumed by a [FutureBuilder] in the view.
  late final Future<String?> recoveryKeyFuture;

  /// Cached recovery key value for the copy action.
  String? _recoveryKey;

  @override
  void initState() {
    super.initState();
    listenIgnoredUser();
    recoveryKeyFuture = _fetchRecoveryKey();
  }

  @override
  void dispose() {
    _recoveryKey = null;
    ignoredUsersStreamSub?.cancel();
    ignoredUsersNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SettingsSecurityView(this);

  Future<String?> _fetchRecoveryKey() async {
    final getRecoveryWords = ref.read(getRecoveryWordsUseCaseProvider);
    try {
      final words = await getRecoveryWords.execute();
      if (!mounted) return null;
      return _recoveryKey = words.words;
    } on GetRecoveryWordsException {
      return null;
    }
  }

  /// Copies the recovery key to clipboard after showing a security warning dialog.
  /// The warning informs the user that this secret grants access to all
  /// encrypted messages.
  Future<void> copyRecoveryKey() async {
    final key = _recoveryKey;
    if (key == null) return;

    final l10n = L10n.of(context)!;
    final confirmed = await showConfirmAlertDialog(
      context: context,
      title: l10n.recoveryKey,
      message: l10n.recoveryKeyWarningMessage,
      okLabel: l10n.copy,
      cancelLabel: l10n.cancel,
    );
    if (!mounted || confirmed != ConfirmResult.ok) return;

    await TwakeClipboard.instance.copyText(key);
    if (!mounted) return;
    TwakeSnackBar.show(context, l10n.recoveryKeyCopiedToClipboard);
  }

  void changePasswordAccountAction() async {
    final l10n = L10n.of(context)!;
    final input = await showTextInputDialog(
      builder: TwakeThemes.filledFields,
      useRootNavigator: false,
      context: context,
      title: l10n.changePassword,
      okLabel: l10n.ok,
      cancelLabel: l10n.cancel,
      textFields: [
        DialogTextField(
          hintText: l10n.chooseAStrongPassword,
          obscureText: true,
          minLines: 1,
          maxLines: 1,
        ),
        DialogTextField(
          hintText: l10n.repeatPassword,
          obscureText: true,
          minLines: 1,
          maxLines: 1,
        ),
      ],
    );
    if (!mounted || input == null) return;
    final success = await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () => client.changePassword(input.last, oldPassword: input.first),
    );
    if (!mounted) return;
    if (success.error == null) {
      TwakeSnackBar.show(context, l10n.passwordHasBeenChanged);
    }
  }

  void setAppLockAction() async {
    final l10n = L10n.of(context)!;
    final currentLock = await secureStorage.read(key: SettingKeys.appLockKey);
    if (!mounted) return;
    if (currentLock?.isNotEmpty ?? false) {
      await AppLock.of(context)!.showLockScreen();
    }
    if (!mounted) return;
    final newLock = await showTextInputDialog(
      builder: TwakeThemes.filledFields,
      useRootNavigator: false,
      context: context,
      title: l10n.pleaseChooseAPasscode,
      message: l10n.pleaseEnter4Digits,
      cancelLabel: l10n.cancel,
      textFields: [
        DialogTextField(
          validator: (text) {
            if (text!.isEmpty ||
                (text.length == 4 && int.tryParse(text)! >= 0)) {
              return null;
            }
            return l10n.pleaseEnter4Digits;
          },
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLines: 1,
          minLines: 1,
        ),
      ],
    );
    if (!mounted || newLock == null) return;
    await secureStorage.write(
      key: SettingKeys.appLockKey,
      value: newLock.single,
    );
    if (!mounted) return;
    if (newLock.single.isEmpty) {
      AppLock.of(context)!.disable();
    } else {
      AppLock.of(context)!.enable();
    }
  }

  void showBootstrapDialog(BuildContext context) async {
    await BootstrapDialog(client: client).show();
  }

  Future<void> dehydrateAction() => dehydrateDevice(context, client);

  static Future<void> dehydrateDevice(
    BuildContext context,
    Client client,
  ) async {
    final l10n = L10n.of(context)!;
    final response = await showOkCancelAlertDialog(
      context: context,
      isDestructiveAction: true,
      title: l10n.dehydrate,
      message: l10n.dehydrateWarning,
    );
    if (response != OkCancelResult.ok) return;

    final file = await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () async {
        final export = await client.exportDump();
        if (export == null) throw Exception('Export data is null.');

        final exportBytes = Uint8List.fromList(
          const Utf8Codec().encode(export),
        );

        final exportFileName =
            'fluffychat-export-${DateFormat(DateFormat.YEAR_MONTH_DAY).format(DateTime.now())}.fluffybackup';

        return MatrixFile(bytes: exportBytes, name: exportFileName);
      },
    );

    file.result?.downloadFile(context);
  }

  Future<void> copyPublicKey() async {
    TwakeClipboard.instance.copyText(client.fingerprintKey.beautified);
    TwakeSnackBar.show(context, L10n.of(context)!.copiedPublicKeyToClipboard);
  }

  void listenIgnoredUser() {
    ignoredUsersNotifier.value = client.ignoredUsers;
    ignoredUsersStreamSub = client.ignoredUsersStream.listen((value) {
      ignoredUsersNotifier.value = client.ignoredUsers;
    });
  }
}
