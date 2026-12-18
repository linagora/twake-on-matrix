import 'package:twake_chat/config/default_power_level_member.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_info_body.dart';
import 'package:twake_chat/pages/profile_info/profile_info_page.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/utils/search/search_engine.dart';
import 'package:twake_chat/utils/search/search_options.dart';
import 'package:twake_chat/widgets/twake_cupertino_page.dart';
import 'package:flutter/material.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';

extension UserExtension on User {
  static const double fixedDialogWidth = 448;

  static const EdgeInsets closeButtonPadding = EdgeInsets.all(16);

  DefaultPowerLevelMember get getDefaultPowerLevelMember {
    return DefaultPowerLevelMember.getDefaultPowerLevelByUsersDefault(
      usersDefault: powerLevel.level,
    );
  }

  bool get isOwnerRole {
    return getDefaultPowerLevelMember == DefaultPowerLevelMember.owner;
  }

  bool get isBanned {
    return membership == Membership.ban;
  }

  Future openProfileView({
    required BuildContext context,
    VoidCallback? onUpdatedMembers,
    VoidCallback? onTransferOwnershipSuccess,
  }) {
    final responsive = getIt.get<ResponsiveUtils>();

    if (responsive.isMobile(context)) {
      Navigator.of(context).push(
        TwakeCupertinoPageRoute(
          builder: (ctx) => ProfileInfoPage(
            roomId: room.id,
            userId: id,
            onUpdatedMembers: onUpdatedMembers,
            onTransferOwnershipSuccess: () {
              Navigator.of(ctx).pop();
              onTransferOwnershipSuccess?.call();
            },
          ),
        ),
      );
      return Future.value();
    }
    return showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        contentPadding: const EdgeInsets.all(0),
        backgroundColor: LinagoraRefColors.material().primary[100],
        surfaceTintColor: Colors.transparent,
        content: SizedBox(
          width: fixedDialogWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Stack(
                  children: [
                    ProfileInfoBody(
                      user: this,
                      onNewChatOpen: () {
                        Navigator.of(dialogContext).pop();
                      },
                      onTransferOwnershipSuccess: () {
                        Navigator.of(dialogContext).pop();
                        onTransferOwnershipSuccess?.call();
                      },
                      onUpdatedMembers: onUpdatedMembers,
                    ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Padding(
                        padding: closeButtonPadding,
                        child: IconButton(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension IterableUsersExtension on Iterable<User> {
  List<User> searchUsers(String keyword) {
    if (keyword.isEmpty) return toList();
    return getIt.get<SearchEngine>().matchAnyField<User>(
      keyword,
      toList(),
      fieldExtractors: [
        (user) => [user.displayName ?? ''],
        (user) => [user.id],
      ],
      options: const SearchOptions(diacriticSensitive: false),
    );
  }
}
