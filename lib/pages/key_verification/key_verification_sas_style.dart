import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class KeyVerificationSasStyle {
  const KeyVerificationSasStyle._();

  static const double mascotWidth = 180;
  static const double mascotHeight = 168;
  static const double verifiedMascotWidth = 180;
  static const double verifiedMascotHeight = 180;

  static const double spinnerSize = 68;
  static Color spinnerColor(BuildContext context) =>
      Theme.of(context).colorScheme.outlineVariant;

  static const EdgeInsets headingPadding = EdgeInsets.all(LinagoraSpacing.base);

  static const double emojiFontSize = 32;

  static const double qrCodeSize = 240;
  static const double cameraSize = 280;
  static const BorderRadius cameraRadius = BorderRadius.all(
    Radius.circular(LinagoraSpacing.base * 2),
  );
  static const double scannedCheckSize = 96;

  static Color primaryColor(BuildContext context) =>
      Theme.of(context).colorScheme.primary;

  // Taller vertical padding than VerifyDeviceView's retry button.
  static const EdgeInsets filledButtonPadding = EdgeInsets.symmetric(
    horizontal: LinagoraSpacing.base * 3,
    vertical: 14,
  );
  static const EdgeInsets numbersButtonPadding = EdgeInsets.symmetric(
    horizontal: LinagoraSpacing.base,
    vertical: LinagoraSpacing.base * 1.5,
  );
  static const double buttonRadius = 100;
  static const double gapEmojiButtons = 28;
  static const double startChattingButtonWidth = 142;

  static TextStyle? titleStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .titleLarge
      ?.copyWith(color: Theme.of(context).colorScheme.onSurface);

  static TextStyle? supportingStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .bodyMedium
      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  static TextStyle? errorStyle(BuildContext context) => supportingStyle(
    context,
  )?.copyWith(color: Theme.of(context).colorScheme.error);

  static TextStyle? textButtonStyle(BuildContext context) => Theme.of(
    context,
  ).textTheme.labelLarge?.copyWith(color: primaryColor(context));

  static TextStyle? filledButtonTextStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelLarge?.copyWith(
        color: Theme.of(context).colorScheme.onPrimary,
      );

  static TextStyle recoveryKeyLabelStyle(BuildContext context) =>
      LinagoraTextTheme.material().labelSmall!.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
      );
}
