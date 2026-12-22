import 'package:desktop_drop/desktop_drop.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/pages/contacts_tab/contacts_controller.dart';
import 'package:twake_chat/pages/contacts_tab/providers/matrix_profile_providers.dart';
import 'package:twake_chat/presentation/extensions/contact/matrix_user_profile_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/pages/chat/add_contact_banner.dart';
import 'package:twake_chat/pages/chat/blocked_message_view.dart';
import 'package:twake_chat/pages/chat/blocked_user_banner.dart';
import 'package:twake_chat/pages/chat/chat.dart';
import 'package:twake_chat/pages/chat/chat_app_bar_title_style.dart';
import 'package:twake_chat/pages/chat/chat_background.dart';
import 'package:twake_chat/pages/chat/chat_device_verifycation_banner/chat_device_verification_banner.dart';
import 'package:twake_chat/pages/chat/chat_view_body_style.dart';
import 'package:twake_chat/pages/chat/chat_view_style.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat_controller.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat_empty_widget.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat_input_row.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat_view_style.dart';
import 'package:twake_chat/pages/chat_draft/providers/is_user_blocked_provider.dart';
import 'package:twake_chat/pages/contacts_tab/widgets/add_contact/add_contact_dialog.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/providers/matrix_client_provider.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:twake_chat/widgets/avatar/avatar.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_emoji_mart/flutter_emoji_mart.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';

class DraftChatView extends StatelessWidget {
  const DraftChatView({super.key, required this.controller});

  final DraftChatScreenState controller;

  DraftChatControllerProvider get _draftChatProvider =>
      draftChatControllerProvider(controller.contactMxId);

  bool _isBlocked(WidgetRef ref) =>
      ref
          .watch(
            isUserBlockedProvider(
              controller.presentationContact.matrixId ?? '',
            ),
          )
          .value ??
      false;

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final isSending = ref.watch(
          _draftChatProvider.select((state) => state.isSending),
        );
        return IgnorePointer(ignoring: isSending, child: child);
      },
      child: KeyboardDismissOnTap(
        child: Scaffold(
          backgroundColor: DraftChatViewStyle.responsive.isMobile(context)
              ? LinagoraSysColors.material().background
              : LinagoraSysColors.material().onPrimary,
          appBar: AppBar(
            backgroundColor: DraftChatViewStyle.responsive.isMobile(context)
                ? LinagoraSysColors.material().surface
                : LinagoraSysColors.material().onPrimary,
            automaticallyImplyLeading: false,
            toolbarHeight: ChatViewStyle.appBarHeight(context),
            title: Padding(
              padding: ChatViewStyle.paddingLeading(context),
              child: Row(
                children: [
                  DraftChatViewStyle.responsive.isMobile(context)
                      ? Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: TwakeIconButton(
                            tooltip: L10n.of(context)!.back,
                            icon: Icons.arrow_back_ios,
                            onTap: () => context.pop(),
                            paddingAll: 8.0,
                            margin: const EdgeInsets.symmetric(vertical: 12.0),
                          ),
                        )
                      : const SizedBox.shrink(),
                  Expanded(
                    child: _EmptyChatTitle(
                      receiverId: controller.presentationContact.matrixId!,
                      displayName: controller.presentationContact.displayName,
                      onTap: controller.onPushDetails,
                    ),
                  ),
                ],
              ),
            ),
            bottom: PreferredSize(
              preferredSize: const Size(double.infinity, 1),
              child: Container(
                color: LinagoraStateLayer(
                  LinagoraSysColors.material().surfaceTint,
                ).opacityLayer1,
                height: 1,
              ),
            ),
          ),
          body: _chatViewBody(context),
        ),
      ),
    );
  }

  Widget _chatViewBody(BuildContext context) {
    // Same desktop_drop issue as ChatViewBody: covered routes still receive
    // drops unless enable is gated on the active draft route.
    final acceptDrops = GoRouterState.of(
      context,
    ).uri.pathSegments.contains('draftChat');

    return Center(
      child: Stack(
        children: [
          const ChatBackground(),
          DropTarget(
            enable: acceptDrops,
            onDragDone: (details) => controller.handleDragDone(details),
            onDragEntered: controller.onDragEntered,
            onDragUpdated: controller.onDragUpdated,
            onDragExited: controller.onDragExited,
            child: Column(
              children: [
                Consumer(
                  builder: (context, ref, _) {
                    if (!_isBlocked(ref)) return const SizedBox.shrink();
                    return Column(
                      children: [
                        TwakeInkWell(
                          onTap: () async => controller.onTapUnblockUser(
                            context: context,
                            client: controller.client,
                            displayName:
                                controller.presentationContact.matrixId ?? '',
                            userID:
                                controller.presentationContact.matrixId ?? '',
                          ),
                          child: const BlockedUserBanner(),
                        ),
                        Divider(
                          height: ChatViewBodyStyle.dividerSize,
                          thickness: ChatViewBodyStyle.dividerSize,
                          color: Theme.of(context).dividerColor,
                        ),
                      ],
                    );
                  },
                ),
                Consumer(
                  builder: (context, ref, child) {
                    final contacts =
                        ref.watch(contactsControllerProvider).asData?.value ??
                        const <UnifiedContact>[];
                    if (controller.isInsideContactManager(contacts)) {
                      return const SizedBox();
                    }

                    return child ?? const SizedBox();
                  },
                  child: AddContactBanner(
                    onTap: () => showAddContactDialog(
                      context,
                      displayName: controller.widget.contact.displayName,
                      matrixId: controller.widget.contact.matrixId,
                    ),
                    show: controller.showAddContactBanner,
                  ),
                ),
                Consumer(
                  builder: (context, ref, _) => ChatDeviceVerificationBanner(
                    client: ref.watch(matrixClientProvider),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: DraftChatEmpty(
                      onTap: () => controller.handleDraftAction(context),
                    ),
                  ),
                ),
                Consumer(
                  builder: (context, ref, _) {
                    if (_isBlocked(ref)) return const BlockedMessageView();
                    final sysColors = LinagoraSysColors.material();
                    return Container(
                      decoration:
                          DraftChatViewStyle.responsive.isMobile(context)
                          ? BoxDecoration(
                              color: sysColors.surface,
                              border: Border(
                                top: BorderSide(
                                  color: LinagoraStateLayer(
                                    sysColors.surfaceTint,
                                  ).opacityLayer3,
                                ),
                              ),
                            )
                          : null,
                      padding: EdgeInsets.only(
                        top: 8,
                        bottom: DraftChatViewStyle.bottomBarInputPadding(
                          context,
                        ),
                      ),
                      child: DraftChatInputRow(
                        onEmojiAction: controller.onEmojiAction,
                        onInputBarChanged: controller.onInputBarChanged,
                        onInputBarSubmitted: controller.onInputBarSubmitted,
                        onSendFileClick: controller.onSendFileClick,
                        textEditingController: controller.sendController,
                        typeAheadFocusNode: controller.inputFocus,
                        typeAheadKey: controller.draftChatComposerTypeAheadKey,
                        focusSuggestionController:
                            controller.focusSuggestionController,
                        inputText: controller.inputText,
                        isSending: ref.watch(
                          _draftChatProvider.select((state) => state.isSending),
                        ),
                        onLongPressAudioRecord:
                            controller.onLongPressAudioRecordInMobile,
                        audioRecordStateNotifier:
                            controller.audioRecordStateNotifier,
                        holdRecordingNotifier: controller.holdRecordingNotifier,
                        startRecording: controller.startRecording,
                        stopRecording: () {
                          if (controller.sendController.text.isNotEmpty) {
                            controller.sendController.clear();
                          }
                          controller.stopRecording();
                        },
                        pauseRecording: controller.pauseRecording,
                        deleteRecording: controller.deleteRecording,
                        sendVoiceMessageAction:
                            (audioFile, duration, waveform) =>
                                controller.sendVoiceMessageAction(
                                  audioFile: audioFile,
                                  time: duration,
                                  waveform: waveform,
                                ),
                        onTapRecorderWeb: () =>
                            controller.onTapRecorderWeb(context: context),
                        onFinishRecorderWeb: controller.sendVoiceMessageWeb,
                        onDeleteRecorderWeb: controller.discardRecordWeb,
                        recordDurationWebNotifier:
                            controller.recordDurationWebNotifier,
                        onPasteImages: controller.onPasteImages,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          ValueListenableBuilder(
            valueListenable: controller.draggingNotifier,
            builder: (context, dragging, _) {
              if (!dragging) return const SizedBox.shrink();
              return Container(
                color: Theme.of(context).scaffoldBackgroundColor.withOpacity(
                  ChatViewBodyStyle.dragOverlayOpacity,
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.upload_outlined, size: 100),
              );
            },
          ),
          ValueListenableBuilder(
            valueListenable: controller.showEmojiPickerComposerNotifier,
            builder: (context, display, _) {
              if (!display) return const SizedBox.shrink();
              return Positioned(
                bottom: 72,
                right: 64,
                child: MouseRegion(
                  onHover: (_) {
                    controller.showEmojiPickerComposerNotifier.value = true;
                  },
                  onExit: (_) async {
                    await Future.delayed(const Duration(seconds: 1));
                    if (!context.mounted) return;
                    controller.showEmojiPickerComposerNotifier.value = false;
                  },
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    width: ChatController.defaultMaxWidthReactionPicker,
                    height: ChatController.defaultMaxHeightReactionPicker,
                    decoration: BoxDecoration(
                      color: LinagoraRefColors.material().primary[100],
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0x0000004D).withOpacity(0.15),
                          offset: const Offset(0, 4),
                          blurRadius: 8,
                          spreadRadius: 3,
                        ),
                        BoxShadow(
                          color: const Color(0x00000026).withOpacity(0.3),
                          offset: const Offset(0, 1),
                          blurRadius: 3,
                          spreadRadius: 0,
                        ),
                      ],
                    ),
                    child: EmojiPicker(
                      emojiData: controller.emojiData,
                      recentEmoji: controller.getRecentEmoji(),
                      configuration: EmojiPickerConfiguration(
                        showRecentTab: true,
                        emojiStyle: Theme.of(context).textTheme.headlineLarge!,
                        searchEmptyTextStyle: Theme.of(context)
                            .textTheme
                            .labelMedium!
                            .copyWith(
                              color: LinagoraRefColors.material().tertiary[30],
                            ),
                        searchEmptyWidget: SvgPicture.asset(
                          Assets.images.searchEmojiEmpty.path,
                        ),
                        searchFocusNode: FocusNode(),
                      ),
                      itemBuilder: (context, emojiId, emoji, callback) {
                        return MouseRegion(
                          onHover: (_) {},
                          child: EmojiItem(
                            textStyle: Theme.of(
                              context,
                            ).textTheme.headlineLarge!,
                            onTap: () {
                              callback(emojiId, emoji);
                            },
                            emoji: emoji,
                          ),
                        );
                      },
                      onEmojiSelected: (emojiId, emoji) {
                        controller.typeEmoji(emoji);
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _EmptyChatTitle extends StatelessWidget {
  const _EmptyChatTitle({
    required this.receiverId,
    this.displayName,
    this.onTap,
  });

  final String receiverId;

  final String? displayName;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      splashColor: Colors.transparent,
      hoverColor: Colors.transparent,
      highlightColor: Colors.transparent,
      onTap: onTap,
      child: FutureBuilder<Profile>(
        future: _getReceiverProfile(context, receiverId),
        builder: (context, snapshot) {
          return Row(
            children: [
              Padding(
                padding: DraftChatViewStyle.emptyChatChildrenPadding,
                child: Hero(
                  tag: 'content_banner',
                  child: Avatar(
                    fontSize: ChatAppBarTitleStyle.avatarFontSize,
                    mxContent: snapshot.data?.avatarUrl,
                    name:
                        snapshot.data?.displayName ?? displayName ?? receiverId,
                    size: ChatAppBarTitleStyle.avatarSize(context),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (snapshot.data?.displayName ?? displayName ?? receiverId)
                          .capitalize(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                        letterSpacing:
                            ChatAppBarTitleStyle.letterSpacingRoomName,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<Profile> _getReceiverProfile(
    BuildContext context,
    String receiverId,
  ) async {
    final profile = await ProviderScope.containerOf(
      context,
      listen: false,
    ).read(matrixUserProfileProvider(receiverId).future);
    return profile.toProfile(receiverId);
  }
}
