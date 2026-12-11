import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/presentation/enum/chat_list/chat_list_enum.dart';
import 'package:twake_chat/presentation/model/chat_list/chat_selection_actions.dart';
import 'package:twake_chat/utils/responsive/responsive_utils.dart';
import 'package:twake_chat/widgets/app_bars/twake_app_bar.dart';
import 'package:twake_chat/widgets/twake_components/twake_header_style.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';

class TwakeHeader extends StatelessWidget implements PreferredSizeWidget {
  final VoidCallback onClearSelection;
  final ValueNotifier<SelectMode> selectModeNotifier;
  final ValueNotifier<List<ConversationSelectionPresentation>>
  conversationSelectionNotifier;
  final VoidCallback onClickAvatar;
  final Widget? connectionStatusHeaderWidget;
  final List<Widget>? actions;
  final List<Widget> capsuleActions;

  const TwakeHeader({
    super.key,
    required this.onClearSelection,
    required this.selectModeNotifier,
    required this.conversationSelectionNotifier,
    required this.onClickAvatar,
    this.connectionStatusHeaderWidget,
    this.actions,
    this.capsuleActions = const [],
  });

  static ResponsiveUtils responsive = getIt.get<ResponsiveUtils>();

  @override
  Size get preferredSize =>
      const Size.fromHeight(TwakeHeaderStyle.toolbarHeight);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: selectModeNotifier,
      builder: (context, selectMode, _) {
        return selectMode == SelectMode.normal
            ? TwakeAppBar(
                backgroundColor: LinagoraSysColors.material().onPrimary,
                title: L10n.of(context)!.chats,
                context: context,
                connectionStatusHeaderWidget: connectionStatusHeaderWidget,
                actions: actions,
                onOpenSettings: onClickAvatar,
                capsuleActions: capsuleActions,
              )
            : AppBar(
                backgroundColor: LinagoraSysColors.material().onPrimary,
                toolbarHeight: TwakeHeaderStyle.toolbarHeight,
                automaticallyImplyLeading: false,
                leadingWidth: TwakeHeaderStyle.leadingWidth,
                title: Align(
                  alignment: TwakeHeaderStyle.alignment,
                  child: Row(
                    mainAxisAlignment: responsive.isMobile(context)
                        ? TwakeHeaderStyle.mobileTitleAllignement
                        : MainAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: TwakeHeaderStyle.flexActions,
                        child: Padding(
                          padding: TwakeHeaderStyle.leadingPadding,
                          child: Row(
                            children: [
                              InkWell(
                                onTap: selectMode == SelectMode.select
                                    ? onClearSelection
                                    : null,
                                borderRadius: BorderRadius.circular(
                                  TwakeHeaderStyle.closeIconSize,
                                ),
                                child: Icon(
                                  Icons.close,
                                  size: TwakeHeaderStyle.closeIconSize,
                                  color: selectMode == SelectMode.select
                                      ? Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant
                                      : Colors.transparent,
                                ),
                              ),
                              ValueListenableBuilder(
                                valueListenable: conversationSelectionNotifier,
                                builder: (context, conversationSelection, _) {
                                  return Padding(
                                    padding: TwakeHeaderStyle
                                        .counterSelectionPadding,
                                    child: Text(
                                      conversationSelection.length.toString(),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyLarge
                                          ?.copyWith(
                                            color:
                                                selectMode == SelectMode.select
                                                ? Theme.of(
                                                    context,
                                                  ).colorScheme.onSurfaceVariant
                                                : Colors.transparent,
                                          ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                centerTitle: true,
              );
      },
    );
  }
}
