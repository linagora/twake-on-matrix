import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_info_body.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_info_body_view_style.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_info_contact_rows.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_info_header.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_status_message.dart';
import 'package:twake_chat/pages/shared_chats/widgets/shared_chats_section.dart';
import 'package:twake_chat/widgets/avatar/secondary_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';

class ProfileInfoBodyView extends StatelessWidget {
  const ProfileInfoBodyView({required this.controller, super.key});

  final ProfileInfoBodyController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.user == null) {
      return const Center(child: CircularProgressIndicator());
    }

    // Scrollable so the body never overflows when the member has extra
    // contact rows (email/phone) or on short viewports.
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (controller.responsive.isMobile(context))
            _buildMobileHeader(context)
          else
            _buildWebHeader(context),
          ProfileStatusMessage(userId: controller.user!.id),
          const SizedBox(height: 16),
          ProfileInfoContactRows(
            user: controller.user!,
            userInfoNotifier: controller.userInfoNotifier,
          ),
          if (!controller.isOwnProfile) ...[
            Padding(
              padding: ProfileInfoBodyViewStyle.actionsPadding,
              child: controller.buildProfileInfoActions(context),
            ),
            Padding(
              padding: ProfileInfoBodyViewStyle.sharedChatsPadding,
              child: SharedChatsSection(
                userId: controller.user!.id,
                onNewChatOpen: controller.widget.onNewChatOpen,
              ),
            ),
          ] else
            const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildMobileHeader(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller.isExpandedAvatar,
      builder: (context, _, _) {
        return AnimatedBuilder(
          animation: controller.animationController,
          builder: (context, _) {
            return Stack(
              children: [
                Positioned.fill(child: _buildAvatarBackground(context)),
                Positioned.fill(child: _buildGradientOverlay(context)),
                Column(
                  children: [
                    ProfileInfoHeader(
                      user: controller.user!,
                      userInfoNotifier: controller.userInfoNotifier,
                      animationController: controller.animationController,
                      onAvatarInfoTap: controller.onAvatarInfoTap,
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildWebHeader(BuildContext context) {
    return ProfileInfoHeader(
      user: controller.user!,
      userInfoNotifier: controller.userInfoNotifier,
      animationController: controller.animationController,
      onAvatarInfoTap: controller.onAvatarInfoTap,
    );
  }

  Widget _buildAvatarBackground(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller.userInfoNotifier,
      builder: (context, userInfo, _) {
        final userInfoData = userInfo.getSuccessOrNull<GetUserInfoSuccess>();
        final displayName =
            userInfoData?.userInfo.displayName ??
            controller.user?.calcDisplayname() ??
            '';
        final rawAvatarUrl = userInfoData?.userInfo.avatarUrl;
        final avatarUrl = (rawAvatarUrl == null || rawAvatarUrl.isEmpty)
            ? controller.user?.avatarUrl
            : (Uri.tryParse(rawAvatarUrl) ?? controller.user?.avatarUrl);
        final userId = controller.user?.id;
        return Consumer(
          builder: (context, ref, _) => SecondaryAvatar(
            animationController: controller.animationController,
            mxContent: avatarUrl,
            name: displayName,
            fontSize: ProfileInfoBodyViewStyle.avatarFontSize,
            presence: userId == null
                ? null
                : ref.watch(personPresenceProvider(userId)).value,
          ),
        );
      },
    );
  }

  Widget _buildGradientOverlay(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withValues(
              alpha: controller.animationController.value,
            ),
          ],
        ),
      ),
    );
  }
}
