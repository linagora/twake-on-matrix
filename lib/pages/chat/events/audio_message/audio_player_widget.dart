import 'dart:async';
import 'dart:io';

import 'package:async/async.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_play_extension.dart';
import 'package:twake_chat/pages/chat/events/audio_message/audio_player_style.dart';
import 'package:twake_chat/pages/chat/events/audio_message/voice_autoplay_controller.dart';
import 'package:twake_chat/pages/chat/events/message/message_style.dart';
import 'package:twake_chat/pages/chat/seen_by_row.dart';
import 'package:twake_chat/pages/drive_save/widgets/drive_save_progress.dart';
import 'package:twake_chat/presentation/mixins/audio_mixin.dart';
import 'package:twake_chat/utils/exception/logged_out_during_download_exception.dart';
import 'package:twake_chat/utils/localized_exception_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/audio_event_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/download_file_extension.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/room_status_extension.dart';
import 'package:twake_chat/utils/size_string.dart';
import 'package:twake_chat/widgets/file_widget/circular_loading_download_widget.dart';
import 'package:twake_chat/widgets/file_widget/message_file_tile_style.dart';
import 'package:twake_chat/widgets/matrix.dart';
import 'package:twake_chat/widgets/twake_components/twake_icon_button.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/event_drive_attachment_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:just_audio/just_audio.dart';
import 'package:linagora_design_flutter/linagora_design_flutter.dart';
import 'package:matrix/matrix.dart';
import 'package:opus_caf_converter_dart/opus_caf_converter_dart.dart';

class AudioPlayerWidget extends ConsumerStatefulWidget {
  final Color color;
  final Event event;
  final Timeline timeline;

  /// The thread whose screen shows this message, null in the chat.
  final String? threadRootId;

  /// Shown under the player when the body differs from the file name.
  final Widget? caption;

  static const int wavesCount = 80;

  static const seekBarKey = ValueKey('audio_seek_bar');

  static const waveformKey = ValueKey('audio_waveform');

  const AudioPlayerWidget(
    this.event, {
    required this.color,
    super.key,
    required this.timeline,
    this.threadRootId,
    this.caption,
  });

  @override
  ConsumerState<AudioPlayerWidget> createState() => AudioPlayerState();
}

enum AudioPlayerStatus { notDownloaded, downloading, downloaded }

/// Downloads [event] and plays it on the shared player of [matrix], unless
/// [canStart] says no once it is downloaded. [onEnded] runs if it plays to the
/// end.
Future<void> playVoiceMessage(
  BuildContext context,
  MatrixState matrix,
  Event event, {
  bool Function()? canStart,
  VoidCallback? onEnded,
}) async {
  if (await _isUnsentFileMissing(event)) return;
  matrix.currentAudioStatus.value = AudioPlayerStatus.downloading;
  matrix.voiceMessageEvent.value = event;
  await matrix.audioPlayer.stop();
  await matrix.audioPlayer.dispose();
  late File file;

  try {
    final matrixFile = await event.downloadAndDecryptAttachment();

    file = await event.writeDecryptedAttachment(
      matrixFile,
      convert:
          Platform.isIOS && matrixFile.mimeType.toLowerCase() == 'audio/ogg'
          ? _convertOggForIOS
          : null,
    );

    matrix.currentAudioStatus.value = AudioPlayerStatus.downloaded;
  } on LoggedOutDuringDownloadException {
    matrix.currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
    return;
  } catch (e, s) {
    Logs().v('Could not download audio file', e, s);
    if (matrix.voiceMessageEvent.value?.eventId == event.eventId) {
      matrix.voiceMessageEvent.value = null;
      matrix.currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toLocalizedString(context))));
    }
    rethrow;
  }
  if (matrix.voiceMessageEvent.value?.eventId != event.eventId) return;
  if (canStart?.call() == false) {
    matrix.voiceMessageEvent.value = null;
    matrix.currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
    return;
  }
  matrix.voiceMessageEvent.value = event;
  await startVoicePlayer(context, matrix, file, onEnded: onEnded);
}

Future<bool> _isUnsentFileMissing(Event event) async {
  final transactionId = event.transactionId;
  if (event.status.isSent || transactionId == null) return false;
  final cached = await event.room.client.database.getFile(
    Uri(scheme: 'cache', host: 'file', path: transactionId),
  );
  return cached == null;
}

Future<void> startVoicePlayer(
  BuildContext context,
  MatrixState matrix,
  File file, {
  VoidCallback? onEnded,
}) async {
  final event = matrix.voiceMessageEvent.value;
  final player = matrix.audioPlayer = AudioPlayer();
  bool isSuperseded() =>
      matrix.voiceMessageEvent.value != event || matrix.audioPlayer != player;
  try {
    await player.setFilePath(file.path);
  } catch (e, s) {
    Logs().w('Could not load audio file', e, s);
    if (isSuperseded()) {
      await player.dispose();
      return;
    }
    matrix.voiceMessageEvent.value = null;
    matrix.currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
    await player.dispose();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(L10n.of(context)!.couldNotPlayAudioFile)),
    );
    return;
  }
  if (isSuperseded()) {
    await player.dispose();
    return;
  }

  // Set up auto-dispose listener managed globally in MatrixState
  matrix.setupAudioPlayerAutoDispose(onCompleted: onEnded);

  player.play().onError((e, s) {
    Logs().e('Could not play audio file', e, s);
    if (!context.mounted) return;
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

Future<File> _convertOggForIOS(File file) async {
  Logs().v('Convert ogg audio file for iOS...');
  final convertedFile = File('${file.path}.caf');
  if (await convertedFile.exists() == false) {
    OpusCaf().convertOpusToCaf(file.path, convertedFile.path);
  }
  return convertedFile;
}

class AudioPlayerState extends ConsumerState<AudioPlayerWidget>
    with AudioMixin, AutomaticKeepAliveClientMixin {
  static const _fileStyle = MessageFileTileStyle();

  final List<double> _calculatedWaveform = [];

  late final MatrixState matrix;

  Duration? _playerDuration;

  String? get fileSize {
    final size = widget.event.content
        .tryGetMap<String, dynamic>('info')
        ?.tryGet<int>('size');
    return size?.sizeString;
  }

  Duration? get _duration => widget.event.audioDuration ?? _playerDuration;

  Future<void> _onButtonTap() async {
    if (widget.event.isSending()) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ScaffoldMessenger.of(matrix.context).clearMaterialBanners();
    });
    if (matrix.voiceMessageEvent.value?.eventId == widget.event.eventId) {
      if (matrix.audioPlayer.isAtEndPosition) {
        matrix.voiceMessageEvent.value = null;
        await matrix.audioPlayer.stop();
        await matrix.audioPlayer.dispose();
        matrix.currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
        await _onButtonTap();
        return;
      }
      if (matrix.audioPlayer.playing == true) {
        matrix.audioPlayer.pause();
      } else {
        matrix.audioPlayer.play().onError((e, s) {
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
      return;
    }

    final autoplay = ref.read(
      voiceAutoplayControllerProvider(
        widget.event.roomId!,
        widget.threadRootId,
      ).notifier,
    );
    try {
      await playVoiceMessage(
        context,
        matrix,
        widget.event,
        onEnded: () => autoplay.voiceMessageEnded(widget.event.eventId),
      );
    } on Exception catch (e, s) {
      Logs().e('AudioPlayerWidget::_onButtonTap', e, s);
    }
  }

  void _seek(AudioPlayer audioPlayer, double fraction) {
    final duration = audioPlayer.duration;
    if (duration == null) return;
    audioPlayer.seek(duration * fraction);
  }

  @override
  void initState() {
    super.initState();
    matrix = Matrix.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (matrix.voiceMessageEvent.value?.eventId == widget.event.eventId) {
        ScaffoldMessenger.of(matrix.context).clearMaterialBanners();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_calculatedWaveform.isNotEmpty) return;
    final waveForm = calculateWaveForm(
      eventWaveForm: widget.event.audioWaveform,
      waveCount: calculateWaveCountAuto(
        minWaves: AudioPlayerStyle.minWaveCount,
        maxWaves: AudioPlayerStyle.maxWaveCount(context),
        durationInSeconds: widget.event.audioDuration?.inSeconds ?? 0,
      ),
    );
    if (waveForm == null) return;
    _calculatedWaveform.addAll(
      calculateWaveHeight(
        waveform: waveForm,
        minHeight: AudioPlayerStyle.minWaveHeight,
        maxHeight: AudioPlayerStyle.maxWaveHeight,
      ),
    );
  }

  @override
  void dispose() {
    if (!PlatformInfos.isMobile) {
      // Stop and dispose audio player asynchronously to avoid blocking dispose
      matrix.audioPlayer
          .stop()
          .then((_) {
            matrix.audioPlayer.dispose();
          })
          .catchError((error) {
            Logs().e('Error disposing audio player', error);
          });

      // Schedule value updates for after the current frame to avoid
      // setState() during widget tree lock
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (matrix.voiceMessageEvent.value?.eventId == widget.event.eventId) {
          matrix.currentAudioStatus.value = AudioPlayerStatus.notDownloaded;
          matrix.voiceMessageEvent.value = null;
        }
      });
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ValueListenableBuilder(
      valueListenable: matrix.currentAudioStatus,
      builder: (context, status, _) {
        return ValueListenableBuilder(
          valueListenable: matrix.voiceMessageEvent,
          builder: (context, event, _) {
            final audioPlayer = event?.eventId != widget.event.eventId
                ? null
                : matrix.audioPlayer;

            return StreamBuilder<Object>(
              stream: audioPlayer == null
                  ? null
                  : StreamGroup.merge([
                      audioPlayer.positionStream.asBroadcastStream(),
                      audioPlayer.playerStateStream.asBroadcastStream(),
                    ]),
              builder: (context, snapshot) {
                // The previous player keeps its duration until the download
                // ends.
                final playerDuration = status == AudioPlayerStatus.downloaded
                    ? audioPlayer?.duration
                    : null;
                _playerDuration = playerDuration ?? _playerDuration;
                final maxPosition = playerDuration?.inMilliseconds ?? 0;
                final position = status == AudioPlayerStatus.downloading
                    ? Duration.zero
                    : audioPlayer?.position ?? Duration.zero;
                final progress = maxPosition <= 0
                    ? 0.0
                    : (position.inMilliseconds / maxPosition).clamp(0.0, 1.0);

                return Padding(
                  padding: const EdgeInsets.only(
                    top: 8.0,
                    bottom: 16.0,
                    left: 8.0,
                    right: 8.0,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MessageStyle.messageBubbleWidth(context),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _playButton(
                          status: status,
                          audioPlayer: audioPlayer,
                          isCurrentAudio:
                              event?.eventId == widget.event.eventId,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_calculatedWaveform.isEmpty)
                                ..._fileInfoBuilder(
                                  audioPlayer: audioPlayer,
                                  playerDuration: playerDuration,
                                  position: position,
                                  progress: progress,
                                )
                              else
                                _SeekArea(
                                  key: AudioPlayerWidget.waveformKey,
                                  progress: progress,
                                  onSeek: audioPlayer == null
                                      ? null
                                      : (f) => _seek(audioPlayer, f),
                                  builder: (progress) => Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: List.generate(
                                      _calculatedWaveform.length,
                                      (index) => _waveItemBuilder(
                                        index: index,
                                        waveHeight: _calculatedWaveform[index],
                                        wavePosition:
                                            progress *
                                            _calculatedWaveform.length,
                                      ),
                                    ),
                                  ),
                                ),
                              if (widget.caption != null) ...[
                                const SizedBox(height: 8),
                                widget.caption!,
                              ],
                              const SizedBox(height: 8),
                              _audioMessageTimeBuilder(
                                duration:
                                    (audioPlayer == null
                                            ? _duration ?? Duration.zero
                                            : position)
                                        .minuteSecondString,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  List<Widget> _fileInfoBuilder({
    required AudioPlayer? audioPlayer,
    required Duration? playerDuration,
    required Duration position,
    required double progress,
  }) {
    final infoStyle = _fileStyle.textInformationStyle(context);
    final info = [_duration?.minuteSecondString, fileSize].nonNulls.join(' · ');
    return [
      Text(
        widget.event.filename,
        style: _fileStyle.textStyle(context),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: 4),
      if (audioPlayer == null) ...[
        if (info.isNotEmpty) Text(info, style: infoStyle),
      ] else ...[
        _SeekArea(
          key: AudioPlayerWidget.seekBarKey,
          progress: progress,
          onSeek: (f) => _seek(audioPlayer, f),
          builder: (progress) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 2,
              backgroundColor: TwakeUiColors.of(context).action.focus,
              valueColor: AlwaysStoppedAnimation<Color>(
                Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ),
        Text(
          '${position.minuteSecondString} / ${(playerDuration ?? _duration ?? Duration.zero).minuteSecondString}',
          style: infoStyle,
        ),
      ],
    ];
  }

  Widget _audioMessageTimeBuilder({required String duration}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        if (_calculatedWaveform.isNotEmpty)
          Text(
            duration,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (widget.event.isPinned) ...[
                  Semantics(
                    container: true,
                    child: TwakeIconButton(
                      tooltip: L10n.of(context)!.pin,
                      icon: Icons.push_pin_outlined,
                      size: MessageStyle.pushpinIconSize,
                      paddingAll: MessageStyle.paddingAllPushpin,
                      margin: EdgeInsets.zero,
                      iconColor: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 4.0),
                ],
                Text(
                  DateFormat("HH:mm").format(widget.event.originServerTs),
                  textScaler: const TextScaler.linear(1.0),
                  style: Theme.of(context).textTheme.bodySmall?.merge(
                    TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                SeenByRow(
                  timelineOverlayMessage: widget.event.timelineOverlayMessage,
                  getSeenByUsers: widget.event.room.getSeenByUsers(
                    widget.timeline,
                    eventId: widget.event.eventId,
                  ),
                  eventStatus: widget.event.status,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _waveItemBuilder({
    required int index,
    required double waveHeight,
    required double wavePosition,
  }) {
    return Container(
      height: waveHeight,
      width: 2,
      alignment: Alignment.center,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(
        color: index < wavePosition
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.primary.withAlpha(70),
        borderRadius: BorderRadius.circular(64),
      ),
    );
  }

  Widget _playButton({
    required AudioPlayerStatus status,
    required AudioPlayer? audioPlayer,
    required bool isCurrentAudio,
  }) => DriveSaveProgress.leading(
    attachment: widget.event.driveAttachment,
    child: _playButtonBuilder(
      status: status,
      audioPlayer: audioPlayer,
      isCurrentAudio: isCurrentAudio,
    ),
  );

  Widget _playButtonBuilder({
    required AudioPlayerStatus status,
    required AudioPlayer? audioPlayer,
    bool isCurrentAudio = false,
  }) {
    final isPlaying =
        audioPlayer?.playing == true && audioPlayer?.isAtEndPosition == false;
    return Semantics(
      container: true,
      button: true,
      label: isPlaying
          ? L10n.of(context)!.pauseVoiceMessage
          : L10n.of(context)!.playVoiceMessage,
      child: InkWell(
        onTap: () async => _onButtonTap(),
        child: status == AudioPlayerStatus.downloading && isCurrentAudio
            ? Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularLoadingDownloadWidget(
                      style: MessageFileTileStyle(),
                    ),
                  ),
                  Container(
                    width: 40,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      status == AudioPlayerStatus.downloaded
                          ? Icons.arrow_downward
                          : Icons.play_arrow,
                      color: Theme.of(context).colorScheme.surface,
                      size: 24,
                    ),
                  ),
                ],
              )
            : Container(
                height: 40,
                width: 40,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isPlaying ? Icons.pause_outlined : Icons.play_arrow,
                  color: Theme.of(context).colorScheme.onPrimary,
                ),
              ),
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}

/// Seeks on a tap, or once at the end of a drag that it previews.
class _SeekArea extends StatefulWidget {
  const _SeekArea({
    super.key,
    required this.progress,
    required this.onSeek,
    required this.builder,
  });

  final double progress;

  final ValueChanged<double>? onSeek;

  final Widget Function(double progress) builder;

  @override
  State<_SeekArea> createState() => _SeekAreaState();
}

class _SeekAreaState extends State<_SeekArea> {
  static const _keyboardStep = 0.1;

  static String _percent(double fraction) =>
      '${(fraction.clamp(0.0, 1.0) * 100).round()}%';

  double? _dragFraction;

  @override
  void didUpdateWidget(_SeekArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Removing the drag recognizer mid-drag calls neither end nor cancel.
    if (widget.onSeek == null) _dragFraction = null;
  }

  double? _fractionAt(Offset position) {
    final width = context.size?.width ?? 0;
    if (width <= 0) return null;
    return (position.dx / width).clamp(0.0, 1.0);
  }

  void _drag(Offset position) =>
      setState(() => _dragFraction = _fractionAt(position));

  void _endDrag() {
    final fraction = _dragFraction;
    setState(() => _dragFraction = null);
    if (fraction != null) widget.onSeek?.call(fraction);
  }

  @override
  Widget build(BuildContext context) {
    final onSeek = widget.onSeek;
    final progress = widget.progress;
    return Semantics(
      container: true,
      label: L10n.of(context)!.voiceMessagePlaybackPosition,
      value: _percent(progress),
      increasedValue: _percent(progress + _keyboardStep),
      decreasedValue: _percent(progress - _keyboardStep),
      onIncrease: onSeek == null
          ? null
          : () => onSeek((progress + _keyboardStep).clamp(0.0, 1.0)),
      onDecrease: onSeek == null
          ? null
          : () => onSeek((progress - _keyboardStep).clamp(0.0, 1.0)),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: onSeek == null
            ? null
            : (details) {
                final fraction = _fractionAt(details.localPosition);
                if (fraction != null) onSeek(fraction);
              },
        onHorizontalDragStart: onSeek == null
            ? null
            : (details) => _drag(details.localPosition),
        onHorizontalDragUpdate: onSeek == null
            ? null
            : (details) => _drag(details.localPosition),
        onHorizontalDragEnd: onSeek == null ? null : (_) => _endDrag(),
        onHorizontalDragCancel: onSeek == null
            ? null
            : () => setState(() => _dragFraction = null),
        child: ExcludeSemantics(
          child: widget.builder(_dragFraction ?? widget.progress),
        ),
      ),
    );
  }
}
