import 'package:twake_chat/pages/chat/chat_input_row_style.dart';
import 'package:twake_chat/pages/chat/send_menu_action.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/widgets/context_menu/context_menu_action.dart';
import 'package:twake_chat/widgets/mixins/twake_context_menu_mixin.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

class ChatInputRowSendBtn extends StatelessWidget with TwakeContextMenuMixin {
  final ValueListenable<String> inputText;
  final ValueNotifier<bool>? sendingNotifier;
  final void Function() onTap;
  final List<SendMenuAction> Function()? menuActions;
  final void Function(SendMenuAction action)? onMenuAction;
  final void Function()? onTapRecorderWeb;
  final void Function()? onFinishRecorderWeb;
  final void Function()? onDeleteRecorderWeb;
  final ValueNotifier<AudioRecordState> audioRecordStateNotifier;

  /// True while the microphone is held: the recorder then has its own
  /// interface.
  final ValueListenable<bool>? holdingRecording;

  const ChatInputRowSendBtn({
    super.key,
    required this.inputText,
    required this.onTap,
    this.menuActions,
    this.onMenuAction,
    this.sendingNotifier,
    this.onTapRecorderWeb,
    required this.audioRecordStateNotifier,
    this.onFinishRecorderWeb,
    this.onDeleteRecorderWeb,
    this.holdingRecording,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: inputText,
      builder: (context, textInput, child) {
        if (textInput.isEmpty) {
          return ListenableBuilder(
            listenable: Listenable.merge([
              audioRecordStateNotifier,
              ?holdingRecording,
            ]),
            builder: (context, _) {
              final audioState = audioRecordStateNotifier.value;
              if (holdingRecording?.value == true ||
                  (PlatformInfos.isMobile &&
                      audioState != AudioRecordState.recording)) {
                return const SizedBox.shrink();
              }
              return Row(
                children: [
                  if (audioState == AudioRecordState.recording) ...[
                    Padding(
                      padding: ChatInputRowStyle.sendIconPadding,
                      child: _labelled(
                        L10n.of(context)!.cancelRecording,
                        TwakeIconButton(
                          hoverColor: Colors.transparent,
                          splashColor: Colors.transparent,
                          size: ChatInputRowStyle.sendIconBtnSize,
                          imagePath: Assets.images.icDeleteRecorderWeb.path,
                          onTap: () => onDeleteRecorderWeb?.call(),
                          paddingAll: 0,
                        ),
                      ),
                    ),
                    Padding(
                      padding: ChatInputRowStyle.sendIconPadding,
                      child: _labelled(
                        L10n.of(context)!.sendVoiceMessage,
                        TwakeIconButton(
                          hoverColor: Colors.transparent,
                          splashColor: Colors.transparent,
                          size: ChatInputRowStyle.sendIconBtnSize,
                          imagePath: Assets.images.icSend.path,
                          onTap: () => onFinishRecorderWeb?.call(),
                          paddingAll: 0,
                        ),
                      ),
                    ),
                  ] else
                    Padding(
                      padding: ChatInputRowStyle.sendIconPadding,
                      child: _labelled(
                        L10n.of(context)!.recordVoiceMessage,
                        TwakeIconButton(
                          hoverColor: Colors.transparent,
                          splashColor: Colors.transparent,
                          size: ChatInputRowStyle.sendIconBtnSize,
                          imagePath: Assets.images.icRecorder.path,
                          onTap: () => onTapRecorderWeb?.call(),
                          paddingAll: 0,
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        }

        if (textInput.isNotEmpty) {
          return child!;
        }

        return const SizedBox();
      },
      child: ValueListenableBuilder(
        valueListenable: sendingNotifier ?? ValueNotifier(false),
        builder: (context, isSending, child) {
          if (isSending) {
            return child!;
          }
          return Padding(
            padding: ChatInputRowStyle.sendIconPadding,
            child: TwakeIconButton(
              hoverColor: Colors.transparent,
              splashColor: Colors.transparent,
              size: ChatInputRowStyle.sendIconBtnSize,
              onTap: onTap,
              onLongPress: menuActions == null
                  ? null
                  : () => _openMenu(context),
              tooltip: L10n.of(context)!.send,
              tooltipTriggerMode: menuActions == null
                  ? null
                  : TooltipTriggerMode.manual,
              imagePath: Assets.images.icSend.path,
              paddingAll: 0,
            ),
          );
        },
        child: const Padding(
          padding: ChatInputRowStyle.sendIconPadding,
          child: Center(
            child: SizedBox(
              width: ChatInputRowStyle.sendIconBtnSize,
              height: ChatInputRowStyle.sendIconBtnSize,
              child: CupertinoActivityIndicator(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _labelled(String label, Widget button) =>
      Semantics(container: true, button: true, label: label, child: button);

  Future<void> _openMenu(BuildContext context) async {
    final actions = menuActions?.call() ?? const [];
    if (actions.isEmpty) return;
    final button = context.findRenderObject()! as RenderBox;
    final index = await showTwakeContextMenu(
      context: context,
      offset: button.localToGlobal(Offset.zero),
      listActions: [
        for (final action in actions)
          ContextMenuAction(
            name: action.getTitle(context),
            icon: action.getIcon(),
          ),
      ],
    );
    if (index is! int || !context.mounted) return;
    onMenuAction?.call(actions[index]);
  }
}
