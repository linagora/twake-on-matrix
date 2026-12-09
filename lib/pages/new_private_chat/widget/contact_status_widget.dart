import 'package:twake_chat/domain/model/contact/contact_status.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ContactStatusWidget extends StatelessWidget {
  final ContactStatus status;

  const ContactStatusWidget({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final inactiveColor = TwakeUiColors.of(context).text.disabled;
    return status == ContactStatus.inactive
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SvgPicture.asset(
                  Assets.images.icStatus.path,
                  colorFilter: ColorFilter.mode(inactiveColor, BlendMode.srcIn),
                ),
                Text(
                  " ${L10n.of(context)!.inactive}",
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: inactiveColor),
                ),
              ],
            ),
          )
        : const SizedBox.shrink();
  }
}
