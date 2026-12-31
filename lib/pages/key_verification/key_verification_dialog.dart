import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/pages/bootstrap/bootstrap_modal_chrome.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/presentation/extensions/contact/matrix_user_profile_extension.dart';
import 'package:twake_chat/pages/key_verification/key_verification_emoji_view.dart';
import 'package:twake_chat/pages/key_verification/key_verification_error_view.dart';
import 'package:twake_chat/pages/key_verification/key_verification_numbers_view.dart';
import 'package:twake_chat/pages/key_verification/key_verification_qr_confirm_view.dart';
import 'package:twake_chat/pages/key_verification/key_verification_qr_scanned_view.dart';
import 'package:twake_chat/pages/key_verification/key_verification_qr_view.dart';
import 'package:twake_chat/pages/key_verification/key_verification_request_view.dart';
import 'package:twake_chat/pages/key_verification/key_verification_styles.dart';
import 'package:twake_chat/pages/key_verification/key_verification_success_view.dart';
import 'package:twake_chat/pages/key_verification/key_verification_waiting_view.dart';
import 'package:twake_chat/presentation/enum/key_verification/key_verification_code_enum.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/key_verification_extension.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/twake_components/twake_text_button.dart';
import 'package:flutter/material.dart';

import 'package:adaptive_dialog/adaptive_dialog.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

import 'package:matrix/encryption.dart';
import 'package:matrix/matrix.dart';

class KeyVerificationDialog extends StatefulWidget {
  /// Shows as a centered modal on web/desktop and a bottom sheet on mobile
  /// via [BootstrapModalChrome], matching the verify-device design.
  Future<void> show(BuildContext context) async {
    await TwakeDialog.showDialogFullScreen(
      builder: () => this,
      barrierDismissible: false,
      useSafeArea: false,
    );
  }

  final KeyVerification request;

  const KeyVerificationDialog({super.key, required this.request});

  @override
  KeyVerificationPageState createState() => KeyVerificationPageState();
}

class KeyVerificationPageState extends State<KeyVerificationDialog> {
  void Function()? originalOnUpdate;
  late final Timer _requestTimeout;

  @override
  void initState() {
    originalOnUpdate = widget.request.onUpdate;
    widget.request.onUpdate = () {
      originalOnUpdate?.call();
      widget.request.refuseScanWithoutQrCode();
      widget.request.removeTrustOfFailedScan();
      setState(() {});
      unawaited(_updateCanSignAfterScan());
    };
    super.initState();
    _requestTimeout = widget.request.startLocalTimeout();
    widget.request.refuseScanWithoutQrCode();
    unawaited(_loadProfile());
    unawaited(_updateCanSignAfterScan());
  }

  bool _canSignAfterScan = false;

  Future<void> _updateCanSignAfterScan() async {
    final canSignAfterScan = await widget.request.canSignAfterScan();
    if (!mounted || canSignAfterScan == _canSignAfterScan) return;
    setState(() => _canSignAfterScan = canSignAfterScan);
  }

  Profile? profile;

  Future<void> _loadProfile() async {
    final userId = widget.request.userId;
    try {
      final data = await ProviderScope.containerOf(
        context,
        listen: false,
      ).read(matrixUserProfileProvider(userId).future);
      if (!mounted) return;
      setState(() => profile = data.toProfile(userId));
    } catch (e) {
      Logs().w('KeyVerificationDialog: no profile for $userId', e);
    }
  }

  @override
  void dispose() {
    _leaveRequest();
    super.dispose();
  }

  void _leaveRequest() {
    _requestTimeout.cancel();
    widget.request.onUpdate =
        originalOnUpdate; // don't want to get updates anymore
    unawaited(widget.request.cancelWhenLeft());
  }

  Future<void> checkInput(String input) async {
    if (input.isEmpty) return;

    final valid = await TwakeDialog.showFutureLoadingDialogFullScreen(
      future: () async {
        // make sure the loading spinner shows before we test the keys
        await Future.delayed(const Duration(milliseconds: 100));
        var valid = false;
        try {
          await widget.request.openSSSS(keyOrPassphrase: input);
          valid = true;
        } catch (_) {
          valid = false;
        }
        return valid;
      },
    );
    if (valid.error != null) {
      await showOkAlertDialog(
        useRootNavigator: false,
        context: context,
        message: L10n.of(context)!.incorrectPassphraseOrKey,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final theme = Theme.of(context);
    User? user;
    final directChatId = widget.request.client.getDirectChatFromUserId(
      widget.request.userId,
    );
    if (directChatId != null) {
      user = widget.request.client
          .getRoomById(directChatId)!
          .unsafeGetUserFromMemoryOrFallback(widget.request.userId);
    }
    final displayName =
        user?.calcDisplayname() ?? widget.request.userId.localpart!;
    Widget? title;
    Widget body;
    final buttons = <Widget>[];
    switch (widget.request.state) {
      case KeyVerificationState.confirmQRScan when widget.request.hasMadeQrCode:
        body = KeyVerificationQrConfirmView(
          isSelfVerification: widget.request.isSelfVerification,
          onConfirm: widget.request.confirmQrScan,
          onReject: () =>
              widget.request.cancelEvenOffline(KeyVerificationCodeEnum.user),
        );
        break;
      case KeyVerificationState.askSSSS:
        // prompt the user for their ssss passphrase / key
        final textEditingController = TextEditingController();
        String input;
        title = Text(l10n.verifyTitle);
        body = Container(
          margin: const EdgeInsets.only(left: 8.0, right: 8.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(l10n.askSSSSSign, style: const TextStyle(fontSize: 20)),
              Container(height: 10),
              TextField(
                controller: textEditingController,
                autofocus: false,
                autocorrect: false,
                onSubmitted: (s) {
                  input = s;
                  checkInput(input);
                },
                minLines: 1,
                maxLines: 1,
                obscureText: true,
                decoration: InputDecoration(
                  hintText: l10n.passphraseOrKey,
                  prefixStyle: TextStyle(color: theme.primaryColor),
                  suffixStyle: TextStyle(color: theme.primaryColor),
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        );
        buttons.add(
          TwakeTextButton(
            onTap: () => checkInput(textEditingController.text),
            message: l10n.submit,
            borderHover: KeyVerificationStyles.borderHoverButtonWaningBanner,
            styleMessage: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
            ),
            margin: KeyVerificationStyles.marginButtonWarningBanner,
            buttonDecoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              borderRadius: const BorderRadius.all(Radius.circular(100)),
            ),
          ),
        );
        buttons.add(
          TwakeTextButton(
            onTap: () => widget.request.openSSSS(skip: true),
            message: l10n.skip,
            borderHover: KeyVerificationStyles.borderHoverButtonWaningBanner,
            styleMessage: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
            ),
            margin: KeyVerificationStyles.marginButtonWarningBanner,
            buttonDecoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              borderRadius: const BorderRadius.all(Radius.circular(100)),
            ),
          ),
        );
        break;
      case KeyVerificationState.askAccept:
        // View owns title + body + actions — avoid a second title/button
        // layer from the outer dialog chrome below.
        body = KeyVerificationRequestView(
          displayName: displayName,
          avatarUri: profile?.avatarUrl ?? user?.avatarUrl,
          onAccept: widget.request.acceptVerification,
          onReject: () => widget.request.rejectVerification().then((_) {
            if (context.mounted) Navigator.maybePop(context);
          }),
        );
        break;
      case KeyVerificationState.askChoice when widget.request.offersQrCode:
        body = KeyVerificationQrView(
          qrData: widget.request.qrCodeBytes,
          isSelfVerification: widget.request.isSelfVerification,
          comparesEmojis: widget.request.appSupportsEmojis,
          onCompareSas: widget.request.canCompareSas
              ? widget.request.startSasInstead
              : null,
          onScan: widget.request.canScanQrCode && _canSignAfterScan
              ? widget.request.verifyScannedCode
              : null,
        );
        break;
      case KeyVerificationState.showQRSuccess:
        body = KeyVerificationQrScannedView(
          isSelfVerification: widget.request.isSelfVerification,
        );
        break;
      case KeyVerificationState.askChoice:
      case KeyVerificationState.confirmQRScan:
      case KeyVerificationState.waitingAccept:
        body = const KeyVerificationWaitingView();
        break;
      case KeyVerificationState.askSas:
        if (widget.request.sasTypes.contains('emoji')) {
          body = KeyVerificationEmojiView(
            emojis: widget.request.sasEmojis,
            onDontMatch: widget.request.rejectSas,
            onMatch: widget.request.acceptSas,
          );
        } else {
          body = KeyVerificationNumbersView(
            numbers: widget.request.sasNumbers,
            onDontMatch: widget.request.rejectSas,
            onMatch: widget.request.acceptSas,
          );
        }
        break;
      case KeyVerificationState.waitingSas:
        final acceptText = widget.request.sasTypes.contains('emoji')
            ? l10n.waitingPartnerEmoji
            : l10n.waitingPartnerNumbers;
        body = Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CircularProgressIndicator.adaptive(strokeWidth: 2),
            const SizedBox(height: 10),
            Text(acceptText, textAlign: TextAlign.center),
          ],
        );
        break;
      case KeyVerificationState.done:
        body = KeyVerificationSuccessView(
          onStartChatting: () => Navigator.maybePop(context),
        );
        break;
      case KeyVerificationState.error:
        body = KeyVerificationErrorView(
          canceledCode: widget.request.canceledCode,
          canceledReason: widget.request.canceledReason,
          onClose: () => Navigator.maybePop(context),
        );
        break;
    }
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null) ...[
          DefaultTextStyle.merge(
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
            child: title,
          ),
          const SizedBox(height: 12),
        ],
        body,
        if (buttons.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: buttons),
        ],
      ],
    );

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _leaveRequest();
      },
      child: BootstrapModalChrome(
        onClose: () => Navigator.pop(context),
        // Mobile sheet scrolls already; wrap the web modal for short viewports.
        content: ResponsiveUtils().isMobile(context)
            ? content
            : ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.8,
                ),
                child: SingleChildScrollView(child: content),
              ),
      ),
    );
  }
}
