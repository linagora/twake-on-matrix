import 'package:twake_chat/pages/chat/chat_view_body_style.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class BlockedUserBanner extends StatelessWidget {
  const BlockedUserBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: ChatViewBodyStyle.blockedUserBannerHeight,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondaryContainer,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SvgPicture.asset(
            Assets.images.icFrontHand.path,
            width: 16,
            height: 16,
            colorFilter: ColorFilter.mode(
              Theme.of(context).colorScheme.primary,
              BlendMode.srcIn,
            ),
          ),
          Text(
            L10n.of(context)!.unblockUser,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
