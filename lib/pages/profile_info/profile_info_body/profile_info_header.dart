import 'package:dartz/dartz.dart' hide State;
import 'package:twake_chat/app_state/failure.dart';
import 'package:twake_chat/app_state/success.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/model/user_info/user_info.dart';
import 'package:twake_chat/pages/profile_info/profile_info_body/profile_info_body_view_style.dart';
import 'package:twake_chat/domain/presence/entities/person_presence.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/presentation/extensions/person_presence_extension.dart';
import 'package:twake_chat/providers/person_presence_provider.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/widgets/avatar/presence_status_badge.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';

class ProfileInfoHeader extends ConsumerStatefulWidget {
  const ProfileInfoHeader({
    required this.user,
    required this.userInfoNotifier,
    required this.animationController,
    required this.onAvatarInfoTap,
    super.key,
  });

  final User user;
  final ValueNotifier<Either<Failure, Success>> userInfoNotifier;
  final AnimationController animationController;
  final VoidCallback onAvatarInfoTap;

  @override
  ConsumerState<ProfileInfoHeader> createState() => _ProfileInfoHeaderState();
}

class _ProfileInfoHeaderState extends ConsumerState<ProfileInfoHeader> {
  bool isTextSelected = false;

  final responsive = getIt.get<ResponsiveUtils>();

  @override
  Widget build(BuildContext context) {
    if (responsive.isMobile(context)) {
      return _buildMobileHeader(context);
    }
    return _buildNonMobileHeader(context);
  }

  Widget _buildMobileHeader(BuildContext context) {
    final presence = ref.watch(personPresenceProvider(widget.user.id)).value;
    final sysColors = LinagoraSysColors.material();

    return ValueListenableBuilder(
      valueListenable: widget.userInfoNotifier,
      builder: (context, userInfo, child) {
        final userInfoModel = userInfo
            .getSuccessOrNull<GetUserInfoSuccess>()
            ?.userInfo;
        final displayName =
            userInfoModel?.displayName ?? widget.user.calcDisplayname();

        return SelectionArea(
          onSelectionChanged: (value) {
            final newSelected = value != null && value.plainText.isNotEmpty;
            if (newSelected != isTextSelected) {
              setState(() => isTextSelected = newSelected);
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (!isTextSelected) {
                widget.onAvatarInfoTap();
                return;
              }
              FocusScope.of(context).unfocus();
            },
            child: Container(
              height: Tween<double>(
                begin: ProfileInfoBodyViewStyle.minAvatarBackgroundHeight,
                end: ProfileInfoBodyViewStyle.maxAvatarBackgroundHeight,
              ).transform(widget.animationController.value),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  const SizedBox(
                    height: ProfileInfoBodyViewStyle.avatarSize,
                    width: ProfileInfoBodyViewStyle.avatarSize,
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Tween<Alignment>(
                      begin: Alignment.center,
                      end: Alignment.centerLeft,
                    ).transform(widget.animationController.value),
                    child: Text(
                      displayName,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: ColorTween(
                          begin: sysColors.onSurface,
                          end: sysColors.onPrimary,
                        ).transform(widget.animationController.value),
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (presence != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Tween<Alignment>(
                        begin: Alignment.center,
                        end: Alignment.centerLeft,
                      ).transform(widget.animationController.value),
                      child: PresenceSubtitle(
                        presence: presence,
                        style:
                            ProfileInfoBodyViewStyle.presenceTextStyle(
                              context,
                              isOnline:
                                  presence.status == PresenceStatus.online,
                            )?.copyWith(
                              color: ColorTween(
                                begin: sysColors.onSurface,
                                end: sysColors.onPrimary,
                              ).transform(widget.animationController.value),
                            ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNonMobileHeader(BuildContext context) {
    final presence = ref.watch(personPresenceProvider(widget.user.id)).value;

    return ValueListenableBuilder(
      valueListenable: widget.userInfoNotifier,
      builder: (context, userInfo, child) {
        final userInfoModel = userInfo
            .getSuccessOrNull<GetUserInfoSuccess>()
            ?.userInfo;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: ProfileInfoBodyViewStyle.avatarPadding,
              child: PresenceStatusBadge(
                presence: presence,
                size: ProfileInfoBodyViewStyle.nonMobileAvatarSize,
                child: _buildAvatarWidget(
                  context: context,
                  userInfo: userInfo,
                  userInfoModel: userInfoModel,
                ),
              ),
            ),
            Text(
              userInfoModel?.displayName ?? widget.user.calcDisplayname(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .extension<LinagoraTextThemeExtension>()!
                  .bodyMedium2
                  .copyWith(color: LinagoraSysColors.material().onSurface),
            ),
            if (presence != null) ...[
              const SizedBox(height: 8),
              PresenceSubtitle(
                presence: presence,
                style: ProfileInfoBodyViewStyle.presenceTextStyle(
                  context,
                  isOnline: presence.status == PresenceStatus.online,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildAvatarWidget({
    required BuildContext context,
    required Either<Failure, Success> userInfo,
    required UserInfo? userInfoModel,
  }) {
    return userInfo.fold(
      (failure) {
        return Avatar(
          mxContent: widget.user.avatarUrl,
          name: userInfoModel?.displayName ?? widget.user.calcDisplayname(),
          size: ProfileInfoBodyViewStyle.nonMobileAvatarSize,
        );
      },
      (success) {
        if (success is GettingUserInfo) {
          return const SizedBox(
            width: ProfileInfoBodyViewStyle.nonMobileAvatarSize,
            height: ProfileInfoBodyViewStyle.nonMobileAvatarSize,
            child: Center(child: CupertinoActivityIndicator(animating: true)),
          );
        }
        if (success is GetUserInfoSuccess) {
          return Avatar(
            mxContent: userInfoModel?.avatarUrl != null
                ? Uri.tryParse(userInfoModel?.avatarUrl ?? '')
                : widget.user.avatarUrl,
            name: userInfoModel?.displayName ?? widget.user.calcDisplayname(),
            size: ProfileInfoBodyViewStyle.nonMobileAvatarSize,
          );
        }
        return Avatar(
          mxContent: widget.user.avatarUrl,
          name: userInfoModel?.displayName ?? widget.user.calcDisplayname(),
          size: ProfileInfoBodyViewStyle.nonMobileAvatarSize,
        );
      },
    );
  }
}

@visibleForTesting
class PresenceSubtitle extends StatelessWidget {
  const PresenceSubtitle({
    super.key,
    required this.presence,
    required this.style,
  });

  final PersonPresence presence;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final statusMessage = presence.statusMessage;
    final presenceText = Text(presence.localizedPresence(l10n), style: style);
    if (statusMessage == null) return presenceText;
    // The status gives way first so the presence always stays visible.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            '$statusMessage$presenceSubtitleSeparator',
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        presenceText,
      ],
    );
  }
}
