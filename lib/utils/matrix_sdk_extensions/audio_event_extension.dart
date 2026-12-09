import 'package:matrix/matrix.dart';

extension AudioEventExtension on Event {
  /// Above this size an audio shows as a file to download, as on the web.
  static const maxPlayableAudioSize = 20 * 1024 * 1024;

  Duration? get audioDuration {
    final ms =
        content.tryGetMap<String, Object?>('info')?.tryGet<int>('duration') ??
        content
            .tryGetMap<String, Object?>('org.matrix.msc1767.audio')
            ?.tryGet<int>('duration');
    return ms == null || ms <= 0 ? null : Duration(milliseconds: ms);
  }

  List<int>? get audioWaveform => content
      .tryGetMap<String, Object?>('org.matrix.msc1767.audio')
      ?.tryGetList<int>('waveform');

  bool get showsWaveform => audioWaveform?.isNotEmpty ?? false;

  bool get playsInBubble {
    final size = content
        .tryGetMap<String, Object?>('info')
        ?.tryGet<int>('size');
    return size == null || size <= maxPlayableAudioSize;
  }
}
