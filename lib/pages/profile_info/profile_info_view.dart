import 'package:twake_chat/pages/profile_info/profile_info_page.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_info_body.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ProfileInfoView extends StatelessWidget {
  const ProfileInfoView(
    this.controller, {
    super.key,
    this.onUpdatedMembers,
    this.onTransferOwnershipSuccess,
  });

  final ProfileInfoPageState controller;

  final VoidCallback? onUpdatedMembers;

  final VoidCallback? onTransferOwnershipSuccess;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TwakeAppBar(
        title: L10n.of(context)?.profileInfo ?? "",
        leading: TwakeIconButton(
          paddingAll: 8,
          splashColor: Colors.transparent,
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
          onTap: () => Navigator.of(context).pop(),
          icon: Icons.arrow_back_ios,
          tooltip: L10n.of(context)!.back,
        ),
        enableLeftTitle: true,
        centerTitle: true,
        withDivider: true,
        context: context,
      ),
      body: ProfileInfoBody(
        user: controller.user,
        onNewChatOpen: controller.widget.onNewChatOpen,
        onUpdatedMembers: onUpdatedMembers,
        onTransferOwnershipSuccess: onTransferOwnershipSuccess,
      ),
    );
  }
}
