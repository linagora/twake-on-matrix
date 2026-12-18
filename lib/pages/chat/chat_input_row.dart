import 'package:twake_chat/utils/matrix_sdk_extensions/thread/thread_rules.dart';
import 'package:twake_chat/pages/chat/animate_pause_button.dart';
import 'package:twake_chat/pages/chat/chat_input_row_mobile.dart';
import 'package:twake_chat/pages/chat/chat_input_row_send_btn.dart';
import 'package:twake_chat/pages/chat/chat_input_row_style.dart';
import 'package:twake_chat/pages/chat/chat_input_row_web.dart';
import 'package:twake_chat/pages/chat/reply_display.dart';
import 'package:twake_chat/pages/chat/scheduled_messages/widgets/scheduled_messages_button.dart';
import 'package:twake_chat/pages/scribe/widgets/scribe_button.dart';
import 'package:twake_chat/pages/scribe/widgets/scribe_send_hold.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/android_utils.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_file_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/int_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/personalization/display_preferences.dart';
import 'package:twake_chat/providers/personalization/display_preferences_controller.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';
import 'package:twake_chat/providers/drive_config_provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:social_media_recorder/audio_encoder_type.dart';
import 'package:social_media_recorder/screen/social_media_recorder.dart';

import 'chat.dart';
import 'attachment_menu_button.dart';
import 'input_bar/input_bar.dart';
import 'input_bar/input_bar_style.dart';

class ChatInputRow extends StatefulWidget {
  final ChatController controller;

  const ChatInputRow(this.controller, {super.key});

  @override
  State<ChatInputRow> createState() => _ChatInputRowState();
}

class _ChatInputRowState extends State<ChatInputRow> {
  ChatController get controller => widget.controller;

  /// A recording started by holding the microphone has the recorder's own
  /// interface. Any other recording was started by a tap and has the timer,
  /// Cancel and Send of this row.
  final _holding = ValueNotifier(false);

  final _micFocus = FocusNode();

  @override
  void dispose() {
    _holding.dispose();
    _micFocus.dispose();
    super.dispose();
  }

  bool _tapRecording(AudioRecordState state) =>
      state != AudioRecordState.initial && !_holding.value;

  void _recordByTap() => controller.onTapRecorderWeb(context: context);

  Widget _accessibleMic(Widget recorder) => Focus(
    focusNode: _micFocus,
    onKeyEvent: (_, event) {
      if (event is! KeyDownEvent ||
          (event.logicalKey != LogicalKeyboardKey.enter &&
              event.logicalKey != LogicalKeyboardKey.space)) {
        return KeyEventResult.ignored;
      }
      _recordByTap();
      return KeyEventResult.handled;
    },
    child: ListenableBuilder(
      listenable: _micFocus,
      builder: (context, child) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: _micFocus.hasFocus
              ? Border.all(
                  color: LinagoraSysColors.material().primary,
                  width: 2,
                )
              : null,
        ),
        child: child,
      ),
      child: Semantics(
        container: true,
        button: true,
        focusable: true,
        label: L10n.of(context)!.recordVoiceMessage,
        onTap: _recordByTap,
        onFocus: _micFocus.requestFocus,
        excludeSemantics: true,
        child: recorder,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return KeyboardVisibilityBuilder(
      builder: (context, isKeyboardVisible) {
        return Stack(
          alignment: Alignment.centerRight,
          children: [
            Padding(
              padding: _paddingInputRow(
                context: context,
                isKeyboardVisible: isKeyboardVisible,
              ),
              // The modern composer of a wide screen holds its send button.
              child: Consumer(
                builder: (context, ref, _) {
                  final modern = _isModern(context, ref);
                  return Row(
                    crossAxisAlignment:
                        ChatInputRowStyle.responsiveUtils.isMobile(context)
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.center,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: controller.selectMode
                        ? [ActionSelectModeWidget(controller: controller)]
                        : <Widget>[
                            if (ChatInputRowStyle.responsiveUtils.isMobile(
                              context,
                            ))
                              ValueListenableBuilder(
                                valueListenable:
                                    controller.audioRecordStateNotifier,
                                builder: (context, audioState, _) {
                                  if (_tapRecording(audioState)) {
                                    return const SizedBox.shrink();
                                  }

                                  // The enclosing block is gated on
                                  // responsiveUtils.isMobile (viewport-based), so on a
                                  // narrow web viewport it still renders. The native
                                  // picker + popup actions feed the mobile upload
                                  // pipeline (dart:io), which breaks on web — so when
                                  // the actual platform is not mobile, fall back to the
                                  // single "+" button routed through onSendFileClick's
                                  // platform-aware path.
                                  if (!PlatformInfos.isMobile) {
                                    return SizedBox(
                                      height:
                                          ChatInputRowStyle.chatInputRowHeight,
                                      child: TwakeIconButton(
                                        size: ChatInputRowStyle
                                            .chatInputRowMoreBtnSize,
                                        tooltip: L10n.of(context)!.more,
                                        icon: Icons.add_circle_outline,
                                        onTap: () =>
                                            controller.onSendFileClick(context),
                                      ),
                                    );
                                  }

                                  // Single "+" button. Gallery, Documents and Camera
                                  // all live inside its popup menu now.
                                  return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        height: ChatInputRowStyle
                                            .chatInputRowHeight,
                                        child: AttachmentMenuButton(
                                          allowsPoll: !controller.isThread,
                                          onSelected: (action) => controller
                                              .onAttachmentMenuSelected(
                                                context,
                                                action,
                                              ),
                                        ),
                                      ),
                                      ScribeButton(
                                        roomId: controller.room!.id,
                                        draft: controller.sendController,
                                        onRewritten: controller.replaceDraft,
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ValueListenableBuilder(
                              valueListenable:
                                  controller.audioRecordStateNotifier,
                              builder: (context, audioState, _) {
                                if (_tapRecording(audioState)) {
                                  final counter = ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight:
                                          ChatInputRowStyle.chatInputRowHeight,
                                    ),
                                    child: Container(
                                      alignment: Alignment.center,
                                      padding: ChatInputRowStyle
                                          .chatInputRowPaddingMobile,
                                      decoration: BoxDecoration(
                                        borderRadius: ChatInputRowStyle
                                            .chatInputRowBorderRadius,
                                        color: LinagoraSysColors.material()
                                            .onPrimary,
                                        border: Border.all(
                                          color: LinagoraRefColors.material()
                                              .tertiary,
                                          width: 1,
                                        ),
                                      ),
                                      child: _counterAudioWeb(context: context),
                                    ),
                                  );
                                  return Expanded(
                                    child: modern
                                        ? Row(
                                            children: [
                                              Expanded(child: counter),
                                              _sendButton(context),
                                            ],
                                          )
                                        : counter,
                                  );
                                }
                                return Expanded(
                                  child:
                                      ChatInputRowStyle.responsiveUtils
                                          .isMobile(context)
                                      ? _buildMobileInputRow(context)
                                      : _buildWebInputRow(
                                          context,
                                          sendButton: modern
                                              ? _sendButton(context)
                                              : null,
                                        ),
                                );
                              },
                            ),
                            if (!modern) _sendButton(context),
                          ],
                  );
                },
              ),
            ),
            if (PlatformInfos.isMobile && controller.selectMode == false)
              ValueListenableBuilder(
                valueListenable: controller.inputText,
                builder: (context, text, _) {
                  return ValueListenableBuilder(
                    valueListenable: controller.replyEventNotifier,
                    builder: (context, reply, _) {
                      final view = View.maybeOf(context);
                      final bottomInset =
                          (view?.viewInsets.bottom ?? 0) /
                          (view?.devicePixelRatio ?? 0);
                      return ValueListenableBuilder(
                        valueListenable: controller.audioRecordStateNotifier,
                        builder: (context, audioState, _) => Offstage(
                          offstage:
                              text.isNotEmpty ||
                              reply != null ||
                              _tapRecording(audioState),
                          child: Padding(
                            padding: _paddingAudioRow(
                              context: context,
                              isKeyboardVisible: isKeyboardVisible,
                            ),
                            child: _accessibleMic(
                              SocialMediaRecorder(
                                radius: BorderRadius.circular(24),
                                pauseBottomPositioned:
                                    102 +
                                    (isKeyboardVisible ? bottomInset : 16),
                                pauseRightPositioned: 16,
                                resumeDecoration: BoxDecoration(
                                  color: LinagoraSysColors.material().surface,
                                ),
                                soundRecorderWhenLockedDecoration:
                                    BoxDecoration(
                                      borderRadius: ChatInputRowStyle
                                          .chatInputRowBorderRadius,
                                      color: LinagoraSysColors.material()
                                          .onPrimary,
                                      border: Border.all(
                                        color: LinagoraRefColors.material()
                                            .tertiary,
                                        width: 1,
                                      ),
                                    ),
                                decoration: BoxDecoration(
                                  borderRadius: ChatInputRowStyle
                                      .chatInputRowBorderRadius,
                                  color: LinagoraSysColors.material().onPrimary,
                                  border: Border.all(
                                    color:
                                        LinagoraRefColors.material().tertiary,
                                    width: 1,
                                  ),
                                ),
                                microphoneRequestPermission:
                                    controller.onLongPressAudioRecordInMobile,
                                startRecording: () {
                                  Logs().d(
                                    'ChatInputRowMobile:: startRecording',
                                  );
                                  _holding.value = true;
                                  controller.startRecording.call();
                                },
                                stopRecording: (_) {
                                  Logs().d(
                                    'ChatInputRowMobile:: stopRecording',
                                  );
                                  if (controller
                                          .audioRecordStateNotifier
                                          .value !=
                                      AudioRecordState.recording) {
                                    return;
                                  }
                                  if (controller
                                      .sendController
                                      .text
                                      .isNotEmpty) {
                                    controller.sendController.clear();
                                  }
                                  _holding.value = false;
                                  controller.stopRecording.call();
                                },
                                deleteRecording: () {
                                  Logs().d(
                                    'ChatInputRowMobile:: deleteRecording',
                                  );
                                  if (controller
                                      .sendController
                                      .text
                                      .isNotEmpty) {
                                    controller.sendController.clear();
                                  }
                                  _holding.value = false;
                                  controller.stopRecording.call();
                                },
                                pauseRecording: () {
                                  Logs().d(
                                    'ChatInputRowMobile:: pauseRecording',
                                  );
                                  controller.pauseRecording.call();
                                },
                                sendRequestFunction: (soundFile, time, waveFrom) async {
                                  Logs().d(
                                    'ChatInputRowMobile:: sendRequestFunction $soundFile',
                                  );
                                  _holding.value = false;
                                  controller.stopRecording.call();

                                  try {
                                    final file = TwakeAudioFile(
                                      name: soundFile.path,
                                      duration: time.inMilliseconds,
                                      bytes: await soundFile.readAsBytes(),
                                    );
                                    controller.sendVoiceMessageAction(
                                      audioFile: file,
                                      path: soundFile.path,
                                      time: time,
                                      waveform: waveFrom,
                                    );
                                  } catch (error, stackTrace) {
                                    Logs().e(
                                      'ChatInputRowMobile:: sendRequestFunction:',
                                      error,
                                      stackTrace,
                                    );
                                  }
                                },
                                encode: AudioEncoderType.AAC,
                                fullRecordPackageHeight:
                                    ChatInputRowStyle.chatInputRowHeight,
                                initRecordPackageWidth:
                                    ChatInputRowStyle.recorderWidth,
                                cancelTextBackGroundColor: Colors.transparent,
                                cancelText: L10n.of(context)!.cancel,
                                cancelTextStyle: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color:
                                          LinagoraSysColors.material().primary,
                                    ),
                                slideToCancelText: L10n.of(
                                  context,
                                )!.slideToCancel,
                                slideToCancelTextStyle: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: LinagoraRefColors.material()
                                          .neutral[30],
                                    ),
                                counterTextStyle: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: LinagoraRefColors.material()
                                          .neutral[50],
                                    ),
                                slideToCancelPadding: const EdgeInsets.only(
                                  right: 24,
                                ),
                                recordIcon: Icon(
                                  Icons.keyboard_voice_outlined,
                                  color: LinagoraSysColors.material().tertiary,
                                ),
                                soundRecorderWhenLockedWidth:
                                    MediaQuery.of(context).size.width - 16,
                                counterPadding: const EdgeInsets.only(left: 16),
                                micCounterWidget: Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: LinagoraSysColors.material().error,
                                  ),
                                ),
                                pauseSplashColor: LinagoraSysColors.material()
                                    .primary
                                    .withOpacity(0.5),
                                pauseHighlightColor:
                                    LinagoraSysColors.material().primary
                                        .withOpacity(0.2),
                                pauseWidget: const AnimatedPauseButton(),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Widget _counterAudioWeb({required BuildContext context}) {
    return ValueListenableBuilder(
      valueListenable: controller.recordDurationWebNotifier,
      builder: (context, duration, _) {
        return Semantics(
          container: true,
          label: L10n.of(context)!.recordingDuration(
            '${(duration ~/ 60).formatNumberAudioDuration()}:'
            '${(duration % 60).formatNumberAudioDuration()}',
          ),
          child: ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(width: 8),
                AnimatedOpacity(
                  duration: const Duration(seconds: 1),
                  opacity: (duration % 60).isEven ? 1 : 0,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: LinagoraSysColors.material().error,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      (duration ~/ 60).formatNumberAudioDuration(),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: LinagoraRefColors.material().neutral[50],
                      ),
                    ),
                    Text(
                      " : ",
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: LinagoraRefColors.material().neutral[50],
                      ),
                    ),
                    Text(
                      (duration % 60).formatNumberAudioDuration(),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: LinagoraRefColors.material().neutral[50],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  EdgeInsetsGeometry _paddingInputRow({
    required BuildContext context,
    required bool isKeyboardVisible,
  }) {
    if (!ChatInputRowStyle.responsiveUtils.isMobile(context)) {
      return EdgeInsets.zero;
    }

    if (isKeyboardVisible ||
        AndroidUtils.isNavigationButtonsEnabled(
          systemGestureInsets: MediaQuery.systemGestureInsetsOf(context),
        )) {
      return EdgeInsets.zero;
    }
    return const EdgeInsets.only(bottom: 16);
  }

  EdgeInsetsGeometry _paddingAudioRow({
    required BuildContext context,
    required bool isKeyboardVisible,
  }) {
    if (!ChatInputRowStyle.responsiveUtils.isMobile(context)) {
      return EdgeInsets.zero;
    }

    if (isKeyboardVisible ||
        AndroidUtils.isNavigationButtonsEnabled(
          systemGestureInsets: MediaQuery.systemGestureInsetsOf(context),
        )) {
      return EdgeInsets.zero;
    }
    return const EdgeInsets.only(bottom: 16);
  }

  ChatInputRowMobile _buildMobileInputRow(BuildContext context) {
    return ChatInputRowMobile(
      trailing: _scheduledMessagesButton(),
      inputBar: ValueListenableBuilder(
        valueListenable: controller.showEmojiPickerNotifier,
        builder: (context, value, _) {
          return Column(
            children: [
              ReplyDisplay(controller),
              Offstage(offstage: value, child: _buildInputBar(context)),
            ],
          );
        },
      ),
    );
  }

  /// The « modern » composer: a wide screen with the compact style. A phone
  /// keeps its own field.
  bool _isModern(BuildContext context, WidgetRef ref) =>
      !ChatInputRowStyle.responsiveUtils.isMobile(context) &&
      ref.watch(
        displayPreferencesProvider.select(
          (preferences) => preferences.composerStyle == ComposerStyle.compact,
        ),
      );

  Widget _sendButton(BuildContext context) => ScribeSendHold(
    roomId: controller.room!.id,
    child: ChatInputRowSendBtn(
      inputText: controller.inputText,
      onTap: controller.onInputBarSubmitted,
      sendingNotifier: controller.schedulingNotifier,
      menuActions: controller.sendMenuActions,
      onMenuAction: controller.onSendMenuAction,
      onTapRecorderWeb: () => controller.onTapRecorderWeb(context: context),
      audioRecordStateNotifier: controller.audioRecordStateNotifier,
      onDeleteRecorderWeb: controller.discardRecordWeb,
      onFinishRecorderWeb: controller.sendVoiceMessageWeb,
      holdingRecording: _holding,
    ),
  );

  Widget? _scheduledMessagesButton() {
    if (!PlatformInfos.isMobile || controller.isThread) return null;
    final room = controller.room!;
    return Consumer(
      builder: (context, ref, _) {
        if (!identical(ref.watch(activeMatrixClientProvider), room.client)) {
          return const SizedBox.shrink();
        }
        return ScheduledMessagesButton(
          roomId: room.id,
          inputText: controller.inputText,
          replyEvent: controller.replyEventNotifier,
          onTap: controller.openScheduledMessages,
        );
      },
    );
  }

  /// [sendButton], when given, goes in the row of tools under the text.
  Widget _buildWebInputRow(BuildContext context, {Widget? sendButton}) {
    return Consumer(
      builder: (context, ref, _) => ChatInputRowWeb(
        trailing: _scheduledMessagesButton(),
        sendButton: sendButton,
        editEventNotifier: controller.editEventNotifier,
        onCloseEditAction: controller.cancelEditEventAction,
        inputBar: Column(
          children: [ReplyDisplay(controller), _buildInputBar(context)],
        ),
        onTapMoreBtn: () => controller.onSendFileClick(context),
        // A tablet keeps its media picker, and gets the phone's menu only to
        // reach Add from Drive.
        moreButton:
            PlatformInfos.isMobile && ref.watch(driveConfigProvider).isEnabled
            ? AttachmentMenuButton(
                allowsPoll: !controller.isThread,
                iconColor: LinagoraSysColors.material().tertiary,
                onSelected: (action) =>
                    controller.onAttachmentMenuSelected(context, action),
              )
            : null,
        onEmojiAction: controller.onEmojiAction,
      ),
    );
  }

  Widget _buildInputBar(BuildContext context) {
    return InputBar(
      typeAheadKey: controller.chatComposerTypeAheadKey,
      rawKeyboardFocusNode: controller.rawKeyboardListenerFocusNode,
      room: controller.room!,
      minLines: 1,
      maxLines: 8,
      autofocus: PlatformInfos.isDesktopNonSafari,
      keyboardType: TextInputType.multiline,
      textInputAction: null,
      onSubmitted: (_) => controller.onInputBarSubmitted(),
      suggestionsController: controller.suggestionsController,
      typeAheadFocusNode: controller.inputFocus,
      controller: controller.sendController,
      focusSuggestionController: controller.focusSuggestionController,
      suggestionScrollController: controller.suggestionScrollController,
      showEmojiPickerNotifier: controller.showEmojiPickerNotifier,
      decoration: InputDecoration(
        contentPadding: ChatInputRowStyle.contentPadding(context),
        hintText: controller.isThread
            ? L10n.of(context)!.replyInThread
            : L10n.of(context)!.message,
        isDense: true,
        hintMaxLines: 1,
        hintStyle: InputBarStyle.getTypeAheadTextStyle(context).copyWith(
          color: controller.responsive.isMobile(context)
              ? LinagoraRefColors.material().tertiary[50]
              : LinagoraRefColors.material().tertiary[30],
        ),
      ),
      onChanged: controller.onInputBarChanged,
      onPasteImages: controller.onPasteImages,
      loadBotCommands: controller.loadBotCommands,
    );
  }
}

class ActionSelectModeWidget extends StatelessWidget {
  final ChatController controller;

  const ActionSelectModeWidget({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (controller.selectedEvents.first
              .getDisplayEventWithoutEditEvent(controller.timeline!)
              .status
              .isSent)
            SizedBox(
              height: ChatInputRowStyle.chatInputRowHeight,
              child: TextButton(
                onPressed: controller.forwardEventsAction,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    const Icon(Icons.keyboard_arrow_left_outlined),
                    Text(L10n.of(context)!.forward),
                  ],
                ),
              ),
            ),
          if (controller.selectedEvents.length == 1) ...[
            if (controller.selectedEvents.first
                    .getDisplayEventWithoutEditEvent(controller.timeline!)
                    .status
                    .isSent &&
                ThreadRules.canQuoteReply(controller.selectedEvents.first)) ...[
              SizedBox(
                height: ChatInputRowStyle.chatInputRowHeight,
                child: TextButton(
                  onPressed: controller.replyAction,
                  child: Row(
                    children: <Widget>[
                      Text(L10n.of(context)!.reply),
                      const Icon(Icons.keyboard_arrow_right),
                    ],
                  ),
                ),
              ),
            ] else ...[
              const SizedBox.shrink(),
            ],
          ] else if (controller.selectedEvents.first
              .getDisplayEventWithoutEditEvent(controller.timeline!)
              .status
              .isError) ...[
            SizedBox(
              height: ChatInputRowStyle.chatInputRowHeight,
              child: TextButton(
                onPressed: controller.sendAgainAction,
                child: Row(
                  children: <Widget>[
                    Text(L10n.of(context)!.tryToSendAgain),
                    const SizedBox(width: 4),
                    SvgPicture.asset(Assets.images.icSend.path),
                  ],
                ),
              ),
            ),
          ] else ...[
            const SizedBox.shrink(),
          ],
        ],
      ),
    );
  }
}
