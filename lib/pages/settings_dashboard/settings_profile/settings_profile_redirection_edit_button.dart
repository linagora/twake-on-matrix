import 'package:twake_chat/domain/capabilities/models/profile_edit_capabilities.dart';
import 'package:twake_chat/domain/model/extensions/homeserver_summary_extensions.dart';
import 'package:twake_chat/domain/model/user_info/user_info.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/settings_dashboard/common_settings_link.dart';
import 'package:twake_chat/providers/login_homeserver_summary_provider.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/colors/linagora_sys_colors.dart';

class SettingsProfileRedirectionEditButton extends ConsumerWidget {
  const SettingsProfileRedirectionEditButton({
    super.key,
    required this.capabilities,
    required this.userInfo,
  });

  final ProfileEditCapabilities? capabilities;
  final UserInfo? userInfo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final url = commonSettingsLink(
      information: ref
          .watch(loginHomeserverSummaryProvider)
          ?.appTwakeInformation
          ?.commonSettingsInformation,
      userId: ref.watch(matrixClientProvider).userID,
      workplaceFqdn: userInfo?.workplaceFqdn,
    );

    if (capabilities?.canEditAvatar == true ||
        capabilities?.canEditDisplayName == true ||
        url == null) {
      return const SizedBox();
    }

    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 16),
      child: TextButton(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          overlayColor: LinagoraSysColors.material().shadow.withValues(
            alpha: 0.2,
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 14,
            height: 20 / 14,
            color: LinagoraSysColors.material().primary,
          ),
        ),
        onPressed: () => openCommonSettingsLink(context, url),
        child: Text(L10n.of(context)!.edit),
      ),
    );
  }
}
