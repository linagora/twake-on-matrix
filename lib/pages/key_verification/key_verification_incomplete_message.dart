import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/key_verification/key_verification_sas_style.dart';

class KeyVerificationIncompleteMessage extends StatelessWidget {
  const KeyVerificationIncompleteMessage({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Text(
        L10n.of(context)!.confirmQrScanFailed,
        textAlign: TextAlign.center,
        style: KeyVerificationSasStyle.errorStyle(context),
      ),
    );
  }
}
