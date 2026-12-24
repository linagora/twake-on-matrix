import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/key_verification/key_verification_sas_style.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class KeyVerificationNumbersView extends StatelessWidget {
  final List<int> numbers;
  final VoidCallback onDontMatch;
  final VoidCallback onMatch;

  const KeyVerificationNumbersView({
    super.key,
    required this.numbers,
    required this.onDontMatch,
    required this.onMatch,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: KeyVerificationSasStyle.headingPadding,
          child: Text(
            l10n.compareNumbersMatch,
            textAlign: TextAlign.center,
            style: KeyVerificationSasStyle.titleStyle(context),
          ),
        ),
        Text(
          numbers.join('-'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: KeyVerificationSasStyle.emojiFontSize,
          ),
        ),
        const SizedBox(height: LinagoraSpacing.base * 2),
        Row(
          children: [
            Expanded(
              child: LinagoraButton(
                label: l10n.theyDontMatch,
                variant: LinagoraButtonVariant.outlined,
                padding: KeyVerificationSasStyle.numbersButtonPadding,
                onPressed: onDontMatch,
              ),
            ),
            const SizedBox(width: LinagoraSpacing.base),
            Expanded(
              child: LinagoraButton(
                label: l10n.theyMatch,
                padding: KeyVerificationSasStyle.numbersButtonPadding,
                onPressed: onMatch,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
