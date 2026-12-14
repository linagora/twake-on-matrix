import 'dart:math' as math;

import 'package:twake_chat/pages/twake_welcome/twake_welcome.dart';
import 'package:twake_chat/pages/twake_welcome/twake_welcome_view_style.dart';
import 'package:twake_chat/pages/twake_welcome/widgets/twake_welcome_actions.dart';
import 'package:twake_chat/pages/twake_welcome/widgets/twake_welcome_layout.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class TwakeWelcomeView extends StatelessWidget {
  final TwakeWelcomeController controller;

  const TwakeWelcomeView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    // The buttons of the design system take their width from MediaQuery, so a
    // wide desktop window would stretch them across the whole window.
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        size: Size(
          math.min(media.size.width, TwakeWelcomeViewStyle.maxContentWidth),
          media.size.height,
        ),
      ),
      child: _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      extendBody: true,
      appBar: controller.widget.arg?.isAddAnotherAccount == true
          ? AppBar(
              backgroundColor: Colors.transparent,
              leading: TwakeIconButton(
                icon: Icons.arrow_back_ios,
                onTap: () => context.pop(),
                tooltip: L10n.of(context)!.back,
              ),
              elevation: 0,
            )
          : null,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinagoraSysColors.material().linearGradientStartingPage,
        ),
        child: TwakeWelcomeLayout(
          header: const _WelcomeHeader(),
          actions: TwakeWelcomeActions(controller: controller),
        ),
      ),
    );
  }
}

class _WelcomeHeader extends StatelessWidget {
  const _WelcomeHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          Assets.images.logoTwakeWelcome.path,
          width: TwakeWelcomeViewStyle.logoWidth,
          height: TwakeWelcomeViewStyle.logoHeight,
        ),
        Text(
          L10n.of(context)!.descriptionTwakeId,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w500,
            color: Colors.black,
          ),
        ),
      ],
    );
  }
}
