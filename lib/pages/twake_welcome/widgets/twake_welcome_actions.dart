import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:linagora_design_flutter/twake_screen/homeserver_button_widget.dart';
import 'package:twake_chat/config/app_config.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/twake_welcome/twake_welcome.dart';

/// The ways in of the welcome screen, and the privacy policy.
class TwakeWelcomeActions extends StatelessWidget {
  const TwakeWelcomeActions({super.key, required this.controller});

  final TwakeWelcomeController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final colors = LinagoraSysColors.material();
    TextStyle style(Color color, {double size = 17}) =>
        TextStyle(fontSize: size, fontWeight: FontWeight.w500, color: color);

    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (AppConfig.isSaasPlatForm) ...[
            HomeserverButtonWidget(
              title: l10n.createTwakeId,
              textStyle: style(colors.onPrimary),
              onTap: controller.onClickCreateTwakeId,
            ),
            const SizedBox(height: 12),
            HomeserverButtonWidget(
              title: l10n.signIn,
              backgroundColor: colors.surface,
              textStyle: style(colors.primary),
              onTap: controller.onClickSignIn,
            ),
          ],
          const SizedBox(height: 12),
          _PlainLink(
            onTap: controller.goToHomeserverPicker,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                l10n.useYourCompanyServer,
                style: style(colors.primary).copyWith(
                  decoration: TextDecoration.underline,
                  decorationColor: colors.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),
          Text(
            l10n.byContinuingYourAgreeingToOur,
            style: style(colors.outlineVariantDark, size: 12),
          ),
          _PlainLink(
            onTap: controller.onClickPrivacyPolicy,
            child: Text(
              l10n.privacyPolicy,
              style: style(colors.primary, size: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlainLink extends StatelessWidget {
  const _PlainLink({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => InkWell(
    focusColor: Colors.transparent,
    hoverColor: Colors.transparent,
    highlightColor: Colors.transparent,
    overlayColor: WidgetStateProperty.all(Colors.transparent),
    onTap: onTap,
    child: child,
  );
}
