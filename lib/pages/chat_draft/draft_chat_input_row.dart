import 'package:twake_chat/pages/chat/animate_pause_button.dart';
import 'package:twake_chat/pages/chat/chat_input_row_mobile.dart';
import 'package:twake_chat/pages/chat/chat_input_row_send_btn.dart';
import 'package:twake_chat/pages/chat/chat_input_row_style.dart';
import 'package:twake_chat/pages/chat/chat_input_row_web.dart';
import 'package:twake_chat/pages/chat/input_bar/focus_suggestion_controller.dart';
import 'package:twake_chat/pages/chat/input_bar/input_bar.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat_input_row_style.dart';
import 'package:twake_chat/pages/chat_draft/draft_chat_view_style.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_file_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/int_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';
import 'package:matrix/matrix.dart';
import 'package:social_media_recorder/audio_encoder_type.dart';
import 'package:social_media_recorder/screen/social_media_recorder.dart';

class DraftChatInputRow extends StatelessWidget {
  final OnSendFileClick onSendFileClick;
  final ValueNotifier<String> inputText;
  final OnInputBarSubmitted onInputBarSubmitted;
  final bool isSending;
  final OnEmojiAction onEmojiAction;
  final ValueKey typeAheadKey;
  final OnInputBarChanged onInputBarChanged;
  final FocusNode? typeAheadFocusNode;
  final TextEditingController? textEditingController;
  final FocusSuggestionController focusSuggestionController;
  final void Function()? onLongPressAudioRecord;
  final ValueNotifier<AudioRecordState> audioRecordStateNotifier;
  final ValueNotifier<bool>? holdRecordingNotifier;
  final Function()? startRecording;
  final Function()? stopRecording;
  final Function()? pauseRecording;
  final Function()? deleteRecording;
  final void Function(TwakeAudioFile, Duration, List<int>)?
  sendVoiceMessageAction;
  final Function()? onTapRecorderWeb;
  final void Function()? onFinishRecorderWeb;
  final void Function()? onDeleteRecorderWeb;
  final ValueNotifier<int> recordDurationWebNotifier;
  final ValueChanged<List<MatrixFile>>? onPasteImages;

  const DraftChatInputRow({
    super.key,
    required this.onSendFileClick,
    required this.inputText,
    required this.onInputBarSubmitted,
    required this.isSending,
    required this.onEmojiAction,
    required this.typeAheadKey,
    required this.onInputBarChanged,
    this.typeAheadFocusNode,
    this.textEditingController,
    required this.focusSuggestionController,
    this.onLongPressAudioRecord,
    required this.audioRecordStateNotifier,
    this.holdRecordingNotifier,
    this.startRecording,
    this.stopRecording,
    this.sendVoiceMessageAction,
    this.onTapRecorderWeb,
    this.onFinishRecorderWeb,
    this.onDeleteRecorderWeb,
    required this.recordDurationWebNotifier,
    this.pauseRecording,
    this.deleteRecording,
    this.onPasteImages,
  });

  @override
  Widget build(BuildContext context) {
    return KeyboardVisibilityBuilder(
      builder: (context, isKeyboardVisible) {
        return Stack(
          alignment: Alignment.centerRight,
          children: [
            Padding(
              padding: DraftChatInputRowStyle.inputBarPadding(
                context: context,
                isKeyboardVisible: isKeyboardVisible,
              ),
              child: Row(
                crossAxisAlignment:
                    ChatInputRowStyle.responsiveUtils.isMobile(context)
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.center,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (ChatInputRowStyle.responsiveUtils.isMobile(context))
                    ValueListenableBuilder(
                      valueListenable: audioRecordStateNotifier,
                      builder: (context, audioState, _) {
                        if (PlatformInfos.isDesktop &&
                            audioState != AudioRecordState.initial) {
                          return const SizedBox.shrink();
                        }
                        return SizedBox(
                          height: ChatInputRowStyle.chatInputRowHeight,
                          child: TwakeIconButton(
                            size: ChatInputRowStyle.chatInputRowMoreBtnSize,
                            tooltip: L10n.of(context)!.more,
                            icon: Icons.add_circle_outline,
                            onTap: () => onSendFileClick(context),
                          ),
                        );
                      },
                    ),
                  ValueListenableBuilder(
                    valueListenable: audioRecordStateNotifier,
                    builder: (context, audioState, _) {
                      if (PlatformInfos.isDesktop &&
                          audioState != AudioRecordState.initial) {
                        return Expanded(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: ChatInputRowStyle.chatInputRowHeight,
                            ),
                            child: Container(
                              alignment: Alignment.center,
                              padding:
                                  ChatInputRowStyle.chatInputRowPaddingMobile,
                              decoration: BoxDecoration(
                                borderRadius:
                                    ChatInputRowStyle.chatInputRowBorderRadius,
                                color: Theme.of(
                                  context,
                                ).colorScheme.surfaceContainerLowest,
                                border: Border.all(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.outlineVariant,
                                  width: 1,
                                ),
                              ),
                              child: _counterAudioWeb(context: context),
                            ),
                          ),
                        );
                      }
                      return Expanded(
                        child:
                            ChatInputRowStyle.responsiveUtils.isMobile(context)
                            ? _buildMobileInputRow(context)
                            : _buildWebInputRow(context),
                      );
                    },
                  ),
                  _DraftChatSendButton(
                    inputText: inputText,
                    onTap: onInputBarSubmitted,
                    isSending: isSending,
                    onTapRecorderWeb: onTapRecorderWeb,
                    audioRecordStateNotifier: audioRecordStateNotifier,
                    holdRecordingNotifier: holdRecordingNotifier,
                    onFinishRecorderWeb: onFinishRecorderWeb,
                    onDeleteRecorderWeb: onDeleteRecorderWeb,
                  ),
                ],
              ),
            ),
            if (PlatformInfos.isMobile)
              _recoderMobileBuilder(
                context: context,
                isKeyboardVisible: isKeyboardVisible,
              ),
          ],
        );
      },
    );
  }

  Widget _recoderMobileBuilder({
    required BuildContext context,
    required bool isKeyboardVisible,
  }) {
    return ValueListenableBuilder(
      valueListenable: inputText,
      builder: (context, text, _) {
        final view = View.maybeOf(context);
        final bottomInset =
            (view?.viewInsets.bottom ?? 0) / (view?.devicePixelRatio ?? 0);
        return Offstage(
          offstage: text.isNotEmpty,
          child: Padding(
            padding: DraftChatInputRowStyle.inputBarPadding(
              context: context,
              isKeyboardVisible: isKeyboardVisible,
            ),
            child: SocialMediaRecorder(
              radius: BorderRadius.circular(24),
              pauseBottomPositioned:
                  102 + (isKeyboardVisible ? bottomInset : 16),
              pauseRightPositioned: 16,
              resumeDecoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
              ),
              soundRecorderWhenLockedDecoration: BoxDecoration(
                borderRadius: ChatInputRowStyle.chatInputRowBorderRadius,
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  width: 1,
                ),
              ),
              decoration: BoxDecoration(
                borderRadius: ChatInputRowStyle.chatInputRowBorderRadius,
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  width: 1,
                ),
              ),
              microphoneRequestPermission: onLongPressAudioRecord,
              startRecording: () {
                Logs().d('DraftChatInputRow:: startRecording');
                startRecording?.call();
              },
              stopRecording: (_) {
                Logs().d('ChatInputRowMobile:: stopRecording');
                if (audioRecordStateNotifier.value !=
                    AudioRecordState.recording) {
                  return;
                }
                Logs().d('DraftChatInputRow:: stopRecording');
                stopRecording?.call();
              },
              pauseRecording: () {
                Logs().d('DraftChatInputRow:: pauseRecording');
                pauseRecording?.call();
              },
              deleteRecording: () {
                Logs().d('DraftChatInputRow:: deleteRecording');
                deleteRecording?.call();
              },
              sendRequestFunction: (soundFile, time, waveFrom) {
                Logs().d('DraftChatInputRow:: sendRequestFunction $soundFile');
                stopRecording?.call();

                final file = TwakeAudioFile(
                  name: soundFile.path,
                  duration: time.inMilliseconds,
                  bytes: soundFile.readAsBytesSync(),
                );
                sendVoiceMessageAction?.call(file, time, waveFrom);
              },
              encode: AudioEncoderType.AAC,
              fullRecordPackageHeight: ChatInputRowStyle.chatInputRowHeight,
              initRecordPackageWidth: 50,
              cancelTextBackGroundColor: Colors.transparent,
              cancelText: L10n.of(context)!.cancel,
              cancelTextStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
              slideToCancelText: L10n.of(context)!.slideToCancel,
              slideToCancelTextStyle: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurface),
              counterTextStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              slideToCancelPadding: const EdgeInsets.only(right: 24),
              recordIcon: Icon(
                Icons.keyboard_voice_outlined,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              soundRecorderWhenLockedWidth:
                  MediaQuery.of(context).size.width - 16,
              counterPadding: const EdgeInsets.only(left: 16),
              micCounterWidget: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
              pauseSplashColor: Theme.of(
                context,
              ).colorScheme.primary.withOpacity(0.5),
              pauseHighlightColor: Theme.of(
                context,
              ).colorScheme.primary.withOpacity(0.2),
              pauseWidget: const AnimatedPauseButton(),
            ),
          ),
        );
      },
    );
  }

  ChatInputRowMobile _buildMobileInputRow(BuildContext context) {
    return ChatInputRowMobile(inputBar: _buildInputBar(context));
  }

  ChatInputRowWeb _buildWebInputRow(BuildContext context) {
    return ChatInputRowWeb(
      inputBar: _buildInputBar(context),
      onTapMoreBtn: () => onSendFileClick(context),
      onEmojiAction: onEmojiAction,
    );
  }

  Widget _counterAudioWeb({required BuildContext context}) {
    return ValueListenableBuilder(
      valueListenable: recordDurationWebNotifier,
      builder: (context, duration, _) {
        return Row(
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
                  color: Theme.of(context).colorScheme.error,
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
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  " : ",
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  (duration % 60).formatNumberAudioDuration(),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildInputBar(BuildContext context) {
    return Column(
      children: [
        InputBar(
          typeAheadKey: typeAheadKey,
          minLines: DraftChatViewStyle.minLinesInputBar,
          maxLines: DraftChatViewStyle.maxLinesInputBar,
          autofocus: !PlatformInfos.isMobile,
          keyboardType: TextInputType.multiline,
          textInputAction: null,
          onSubmitted: (_) => onInputBarSubmitted(),
          typeAheadFocusNode: typeAheadFocusNode,
          controller: textEditingController,
          decoration: DraftChatViewStyle.bottomBarInputDecoration(context),
          onChanged: onInputBarChanged,
          focusSuggestionController: focusSuggestionController,
          isDraftChat: true,
          onPasteImages: onPasteImages,
        ),
      ],
    );
  }
}

class _DraftChatSendButton extends StatefulWidget {
  const _DraftChatSendButton({
    required this.inputText,
    required this.onTap,
    required this.isSending,
    required this.audioRecordStateNotifier,
    required this.holdRecordingNotifier,
    this.onTapRecorderWeb,
    this.onFinishRecorderWeb,
    this.onDeleteRecorderWeb,
  });

  final ValueNotifier<String> inputText;
  final void Function() onTap;
  final bool isSending;
  final ValueNotifier<AudioRecordState> audioRecordStateNotifier;
  final ValueNotifier<bool>? holdRecordingNotifier;
  final Function()? onTapRecorderWeb;
  final void Function()? onFinishRecorderWeb;
  final void Function()? onDeleteRecorderWeb;

  @override
  State<_DraftChatSendButton> createState() => _DraftChatSendButtonState();
}

class _DraftChatSendButtonState extends State<_DraftChatSendButton> {
  late final ValueNotifier<bool> _isSendingNotifier;

  @override
  void initState() {
    super.initState();
    _isSendingNotifier = ValueNotifier(widget.isSending);
  }

  @override
  void didUpdateWidget(covariant _DraftChatSendButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _isSendingNotifier.value = widget.isSending;
  }

  @override
  void dispose() {
    _isSendingNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChatInputRowSendBtn(
      inputText: widget.inputText,
      onTap: widget.onTap,
      // TODO: [transitional] #3392
      sendingNotifier: _isSendingNotifier,
      onTapRecorderWeb: widget.onTapRecorderWeb,
      audioRecordStateNotifier: widget.audioRecordStateNotifier,
      holdRecordingNotifier: widget.holdRecordingNotifier,
      onFinishRecorderWeb: widget.onFinishRecorderWeb,
      onDeleteRecorderWeb: widget.onDeleteRecorderWeb,
    );
  }
}
