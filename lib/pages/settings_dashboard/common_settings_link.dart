import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/utils/web_link_generator.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/common_settings_information.dart';
import 'package:twake_chat/domain/model/extensions/common_settings/common_settings_extensions.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

String? commonSettingsLink({
  required CommonSettingsInformation? information,
  required String? userId,
  required String? workplaceFqdn,
}) {
  if (information?.enabled == false) return null;
  final workplaceLink = workplaceFqdn == null
      ? null
      : WebLinkGenerator.safeGenerateWebLink(
          workplaceFqdn: workplaceFqdn,
          slug: 'settings',
        );
  if (workplaceLink != null && workplaceLink.isNotEmpty) return workplaceLink;
  return userId == null ? null : information?.completedApplicationUrl(userId);
}

Future<void> openCommonSettingsLink(BuildContext context, String url) async {
  try {
    final launched = await launchUrl(
      Uri.parse(url),
      webOnlyWindowName: '_blank',
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.couldNotLaunchUrl)),
      );
    }
  } catch (e, s) {
    Logs().e('openCommonSettingsLink()', e, s);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.oopsSomethingWentWrong)),
      );
    }
  }
}
