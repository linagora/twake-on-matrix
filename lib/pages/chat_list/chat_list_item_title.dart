import 'package:twake_chat/config/themes.dart';
import 'package:twake_chat/domain/model/room/room_extension.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_title_style.dart';
import 'package:twake_chat/presentation/mixins/chat_list_item_mixin.dart';
import 'package:twake_chat/pages/chat_list/chat_list_item_style.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/date_time_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:twake_chat/utils/room_status_extension.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:matrix/matrix.dart';

class ChatListItemTitle extends StatelessWidget with ChatListItemMixin {
  final Room room;

  final DateTime? originServerTs;

  final String? displayName;

  const ChatListItemTitle({
    super.key,
    required this.room,
    this.originServerTs,
    this.displayName,
  });

  @override
  Widget build(BuildContext context) {
    final displayName =
        this.displayName ??
        room.getLocalizedDisplayname(MatrixLocals(L10n.of(context)!));
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Padding(
                      padding: ChatListItemTitleStyle.paddingRightTitle,
                      child: Text(
                        displayName,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        softWrap: false,
                        style: TwakeThemes.listItemTitleStyle(context),
                      ),
                    ),
                  ),
                  if (room.encrypted)
                    Padding(
                      padding: ChatListItemTitleStyle.paddingLeftIcon,
                      child: SvgPicture.asset(
                        Assets.images.icEncrypted.path,
                        width: ChatListItemTitleStyle.encryptedInconWidth,
                        height: ChatListItemTitleStyle.encryptedInconHeight,
                      ),
                    ),
                  if (room.isFavourite)
                    Padding(
                      padding: ChatListItemTitleStyle.paddingLeftIcon,
                      child: Icon(
                        Icons.push_pin_outlined,
                        size: ChatListItemStyle.readIconSize,
                        color: ChatListItemStyle.pinnedIconColor(context),
                      ),
                    ),
                  if (room.isMuted)
                    Padding(
                      padding: ChatListItemTitleStyle.paddingLeftIcon,
                      child: Icon(
                        Icons.volume_off_outlined,
                        size: ChatListItemStyle.readIconSize,
                        color: ChatListItemStyle.pinnedIconColor(context),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: ChatListItemTitleStyle.paddingLeftIcon,
          child: Row(
            children: [
              if (room.isTypingText(context)) ...[
                Icon(
                  Icons.schedule,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  size: ChatListItemTitleStyle.iconScheduleSize,
                ),
              ],
              Padding(
                padding: ChatListItemTitleStyle.paddingLeftIcon,
                child: Text(
                  (originServerTs ?? room.realLatestEventTime)
                      .localizedTimeShort(context),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
