import 'dart:io';

import 'package:async/async.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_play_extension.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_widget.dart';
import 'package:twake_chat/pages/chat/events/message/display_name_widget.dart';
import 'package:twake_chat/generated/assets.gen.dart';
import 'package:twake_chat/utils/exception/logged_out_during_download_exception.dart';
import 'package:twake_chat/utils/localized_exception_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/download_file_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/voice_message_extension.dart';
import 'package:twake_chat/utils/string_extension.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:just_audio/just_audio.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:opus_caf_converter_dart/opus_caf_converter_dart.dart';

class ChatAudioPlayerWidget extends StatelessWidget {
  final MatrixState? matrix;
  final bool enableBorder;

  const ChatAudioPlayerWidget({
    required this.matrix,
    this.enableBorder = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final defaultAudioStatus = ValueNotifier<AudioPlayerStatus>(
      AudioPlayerStatus.notDownloaded,
    );
    final defaultEvent = ValueNotifier<Event?>(null);
    return ValueListenableBuilder(
      valueListenable: matrix?.currentAudioStatus ?? defaultAudioStatus,
      builder: (context, status, _) {
        return ValueListenableBuilder(
          valueListenable: matrix?.voiceMessageEvent ?? defaultEvent,
          builder: (context, hasEvent, _) {
            if (hasEvent == null) {
              return const SizedBox.shrink();
            }
            final audioPlayer = matrix?.audioPlayer;
            return StreamBuilder<Object>(
              stream: StreamGroup.merge([
                matrix?.audioPlayer.positionStream.asBroadcastStream() ??
                    Stream.value(Duration.zero),
                matrix?.audioPlayer.playerStateStream.asBroadcastStream() ??
                    Stream.value(Duration.zero),
                matrix?.audioPlayer.speedStream.asBroadcastStream() ??
                    Stream.value(Duration.zero),
              ]),
              builder: (context, snapshot) {
                final maxPosition =
                    audioPlayer?.duration?.inMilliseconds.toDouble() ?? 1.0;
                final currentPosition = status == AudioPlayerStatus.downloading
                    ? 0
                    : audioPlayer?.position.inMilliseconds.toDouble() ?? 0.0;
                final progress = maxPosition > 0
                    ? (currentPosition / maxPosition).clamp(0.0, 1.0)
                    : 0.0;
                return Container(
                  constraints: const BoxConstraints(maxHeight: 40),
                  decoration: BoxDecoration(
                    color: LinagoraSysColors.material().onPrimary,
                    border: enableBorder
                        ? Border(
                            top: BorderSide(
                              color: LinagoraStateLayer(
                                LinagoraSysColors.material().surfaceTint,
                              ).opacityLayer3,
                            ),
                          )
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        height: 37,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            Semantics(
                              container: true,
                              button: true,
                              label:
                                  audioPlayer?.playing == true &&
                                      audioPlayer?.isAtEndPosition == false
                                  ? L10n.of(context)!.pauseVoiceMessage
                                  : L10n.of(context)!.playVoiceMessage,
                              child: TwakeIconButton(
                                size: 20,
                                onTap: () async =>
                                    _handlePlayOrPauseAudioPlayer(context),
                                iconColor: LinagoraSysColors.material().primary,
                                icon:
                                    audioPlayer?.playing == true &&
                                        audioPlayer?.isAtEndPosition == false
                                    ? Icons.pause_outlined
                                    : Icons.play_arrow,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _DisplaySenderNameWhenPlayingAudio(
                                event: hasEvent,
                                duration:
                                    audioPlayer?.position.minuteSecondString ??
                                    '',
                              ),
                            ),
                            const SizedBox(width: 8),
                            Row(
                              children: [
                                Semantics(
                                  container: true,
                                  button: true,
                                  label: L10n.of(context)!.playbackSpeed,
                                  value: _speedLabel(audioPlayer?.speed ?? 1.0),
                                  child: InkWell(
                                    onTap: () => _toggleSpeed(audioPlayer),
                                    child: Center(
                                      child: SvgPicture.asset(
                                        _displayAudioSpeed(
                                          audioPlayer?.speed ?? 1.0,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Semantics(
                                  container: true,
                                  button: true,
                                  label: L10n.of(context)!.closePlayer,
                                  child: TwakeIconButton(
                                    onTap: () async =>
                                        _handleCloseAudioPlayer(),
                                    icon: Icons.close,
                                    iconColor: LinagoraRefColors.material()
                                        .tertiary[30],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 2,
                        backgroundColor: LinagoraStateLayer(
                          LinagoraSysColors.material().surfaceTint,
                        ).opacityLayer3,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          LinagoraSysColors.material().primary,
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _handleCloseAudioPlayer() async {
    matrix?.voiceMessageEvent.value = null;
    matrix?.cancelAudioPlayerAutoDispose();
    await matrix?.audioPlayer.stop();
    await matrix?.audioPlayer.dispose();
    matrix?.currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
  }

  Future<File> _handleOggAudioFileIniOS(File file) async {
    Logs().v('Convert ogg audio file for iOS...');
    final convertedFile = File('${file.path}.caf');
    if (await convertedFile.exists() == false) {
      OpusCaf().convertOpusToCaf(file.path, convertedFile.path);
    }
    return convertedFile;
  }

  Future<void> _handlePlayAudioAgain(BuildContext context) async {
    late File file;
    MatrixFile? matrixFile;
    await matrix?.audioPlayer.stop();
    await matrix?.audioPlayer.dispose();
    matrix?.currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
    final currentEvent = matrix?.voiceMessageEvent.value;

    matrix?.currentAudioStatus.value = AudioPlayerStatus.downloading;

    try {
      matrixFile = await currentEvent?.downloadAndDecryptAttachment();

      if (currentEvent == null ||
          matrixFile == null ||
          matrixFile.bytes.isEmpty) {
        throw Exception('Downloaded file has no content');
      }
      file = await currentEvent.writeDecryptedAttachment(
        matrixFile,
        convert:
            Platform.isIOS && matrixFile.mimeType.toLowerCase() == 'audio/ogg'
            ? _handleOggAudioFileIniOS
            : null,
      );

      matrix?.currentAudioStatus.value = AudioPlayerStatus.downloaded;
    } on LoggedOutDuringDownloadException {
      matrix?.currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
      return;
    } catch (e, s) {
      Logs().v('Could not download audio file', e, s);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toLocalizedString(context))));
      rethrow;
    }
    if (!context.mounted) return;

    if (matrix == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.couldNotPlayAudioFile)),
      );
      return;
    }

    matrix!.audioPlayer = AudioPlayer();

    await matrix?.audioPlayer.setFilePath(file.path);

    // Set up auto-dispose listener managed globally in MatrixState
    matrix?.setupAudioPlayerAutoDispose();

    matrix?.audioPlayer.play().onError((e, s) {
      Logs().e('Could not play audio file', e, s);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e?.toLocalizedString(context) ??
                L10n.of(context)!.couldNotPlayAudioFile,
          ),
        ),
      );
    });
  }

  Future<void> _handlePlayOrPauseAudioPlayer(BuildContext context) async {
    final audioPlayer = matrix?.audioPlayer;
    if (audioPlayer == null) return;
    if (audioPlayer.isAtEndPosition) {
      await _handlePlayAudioAgain(context);
      return;
    }

    if (audioPlayer.playing == true) {
      audioPlayer.pause();
    } else {
      audioPlayer.play();
    }
  }

  String _speedLabel(double speed) =>
      '${speed == speed.roundToDouble() ? speed.round() : speed}x';

  String _displayAudioSpeed(double speed) {
    switch (speed) {
      case 0.5:
        return Assets.images.audioSpeed05x.path;
      case 1.0:
        return Assets.images.audioSpeed1x.path;
      case 1.5:
        return Assets.images.audioSpeed15x.path;
      case 2.0:
        return Assets.images.audioSpeed2x.path;
      default:
        return Assets.images.audioSpeed1x.path;
    }
  }

  Future<void> _toggleSpeed(AudioPlayer? audioPlayer) async {
    if (audioPlayer == null) return;
    switch (audioPlayer.speed) {
      case 0.5:
        await audioPlayer.setSpeed(1.0);
        break;
      case 1.0:
        await audioPlayer.setSpeed(1.5);
        break;
      case 1.5:
        await audioPlayer.setSpeed(2);
        break;
      case 2.0:
        await audioPlayer.setSpeed(0.5);
        break;
      default:
        await audioPlayer.setSpeed(1.0);
        break;
    }
  }
}

/// The file name for an audio file, the sender for a voice message.
class _DisplaySenderNameWhenPlayingAudio extends StatelessWidget {
  final Event event;
  final String duration;

  const _DisplaySenderNameWhenPlayingAudio({
    required this.event,
    required this.duration,
  });

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: LinagoraRefColors.material().neutral[50],
    );
    if (!event.isVoiceMessage) {
      return Row(
        children: [
          Flexible(
            child: Text(
              event.filename,
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text('  $duration', style: style),
        ],
      );
    }
    return FutureBuilder<User?>(
      future: event.fetchSenderUser(),
      builder: (context, snapshot) {
        final displayName =
            snapshot.data?.calcDisplayname() ??
            event.senderFromMemoryOrFallback.calcDisplayname();
        return Text(
          "${displayName.shortenDisplayName(maxCharacters: DisplayNameWidget.maxCharactersDisplayNameBubble)}  $duration",
          style: style,
          maxLines: 1,
          overflow: TextOverflow.clip,
        );
      },
    );
  }
}
