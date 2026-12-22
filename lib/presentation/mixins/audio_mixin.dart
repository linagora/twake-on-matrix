import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';
import 'package:twake_chat/utils/matrix_sdk_extensions/matrix_file_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:intl/intl.dart';
import 'package:matrix/matrix.dart';
import 'package:record/record.dart';
import 'package:flutter/material.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';

enum AudioRecordState { initial, recording, recorded, playing, paused }

mixin AudioMixin {
  static const waveCount = 40;
  static const maxRecordDurationInSeconds = 1800; // 30 minutes

  final ValueNotifier<int> recordDurationWebNotifier = ValueNotifier<int>(0);

  Timer? _timerWeb;

  /// Desktop mic recorder. Created on first use, cleared in
  /// [disposeAudioMixin]. Independent of [MatrixState.audioPlayer] playback.
  AudioRecorder? _audioRecorder;

  StreamSubscription<RecordState>? _recordSubWeb;

  StreamSubscription<Amplitude>? _amplitudeSubWeb;

  final List<double> _amplitudeTimelineWeb = [];

  /// WAV of the current recording, kept until it is sent, discarded or the
  /// chat closes, so that the 30-minute auto-stop does not lose it.
  String? _recordedPath;

  bool _stoppedBeforeSend = false;

  bool _isStartingByTap = false;

  final ValueNotifier<AudioRecordState> audioRecordStateNotifier =
      ValueNotifier<AudioRecordState>(AudioRecordState.initial);

  final ValueNotifier<bool> holdRecordingNotifier = ValueNotifier<bool>(false);

  bool get isRecordingTooShort =>
      audioRecordStateNotifier.value == AudioRecordState.recording &&
      recordDurationWebNotifier.value < 1;

  /// Tears down Chat-scoped **recording** only (not Matrix playback).
  ///
  /// Safe if the recorder was never used. Always dispose the
  /// notifiers. Do not couple this to [MatrixState.audioPlayer], which may
  /// keep playing after the chat is closed on mobile.
  void disposeAudioMixin() {
    _timerWeb?.cancel();
    _timerWeb = null;
    _recordSubWeb?.cancel();
    _recordSubWeb = null;
    _amplitudeSubWeb?.cancel();
    _amplitudeSubWeb = null;

    final recorder = _audioRecorder;
    final path = _recordedPath;
    _audioRecorder = null;
    _recordedPath = null;
    _stoppedBeforeSend = false;
    _stopAndDeleteOnDispose(recorder, path);
    _amplitudeTimelineWeb.clear();

    audioRecordStateNotifier.dispose();
    holdRecordingNotifier.dispose();
    recordDurationWebNotifier.dispose();
  }

  Future<void> _stopAndDeleteOnDispose(
    AudioRecorder? recorder,
    String? path,
  ) async {
    try {
      if (recorder != null && await recorder.isRecording()) {
        await recorder.stop();
      }
    } catch (_) {
      // Ignore: the recorder is going away anyway
    }
    await recorder?.dispose();
    await _deleteQuietly(path);
  }

  Future<void> _deleteQuietly(String? path) async {
    if (path == null) return;
    try {
      await File(path).delete();
    } catch (_) {
      // Ignore cleanup errors
    }
  }

  void startRecording() {
    holdRecordingNotifier.value = true;
    audioRecordStateNotifier.value = AudioRecordState.recording;
  }

  void stopRecording() {
    if (!holdRecordingNotifier.value) return;
    audioRecordStateNotifier.value = AudioRecordState.initial;
    holdRecordingNotifier.value = false;
  }

  void pauseRecording() {
    audioRecordStateNotifier.value = AudioRecordState.paused;
  }

  void deleteRecording() => stopRecording();

  /// Creates the desktop mic recorder for this Chat/DraftChat on first use, so
  /// that opening a chat does not start the recorder plugin. Playback uses
  /// [MatrixState.audioPlayer] and is intentionally separate.
  AudioRecorder _ensureAudioRecorder() {
    final existing = _audioRecorder;
    if (existing != null) return existing;

    final recorder = AudioRecorder();
    _audioRecorder = recorder;

    _recordSubWeb = recorder.onStateChanged().listen(_updateRecordStateWeb);

    _amplitudeSubWeb = recorder
        .onAmplitudeChanged(const Duration(milliseconds: 100))
        .listen((amp) {
          var value = 100 + amp.current * 2;
          value = value < 1 ? 1 : value;
          _amplitudeTimelineWeb.add(value);
        });
    return recorder;
  }

  void _updateRecordStateWeb(RecordState recordState) {
    switch (recordState) {
      case RecordState.pause:
        _stopBeforeSend();
        break;
      case RecordState.record:
        _startTimerWeb();
        audioRecordStateNotifier.value = AudioRecordState.recording;
        break;
      case RecordState.stop:
        _timerWeb?.cancel();
        if (!_stoppedBeforeSend) _resetTapRecording();
        break;
    }
  }

  void _stopBeforeSend() {
    _stoppedBeforeSend = true;
    _timerWeb?.cancel();
    _audioRecorder?.stop();
  }

  void _resetTapRecording() {
    _timerWeb?.cancel();
    _stoppedBeforeSend = false;
    recordDurationWebNotifier.value = 0;
    if (holdRecordingNotifier.value) return;
    audioRecordStateNotifier.value = AudioRecordState.initial;
  }

  void _startTimerWeb() {
    _timerWeb?.cancel();

    _timerWeb = Timer.periodic(const Duration(seconds: 1), (_) {
      recordDurationWebNotifier.value++;

      // Auto-stop recording when reaching max duration (30 minutes)
      if (recordDurationWebNotifier.value >= maxRecordDurationInSeconds) {
        _stopBeforeSend();
      }
    });
  }

  Future<bool> ensureMicrophonePermission(
    BuildContext context,
    AudioRecorder recorder,
  ) async {
    if (await recorder.hasPermission()) return true;
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(L10n.of(context)!.microphonePermissionDeniedOnWeb),
        ),
      );
    }
    return false;
  }

  Future<void> onTapRecorderWeb({required BuildContext context}) async {
    if (_isStartingByTap ||
        audioRecordStateNotifier.value != AudioRecordState.initial) {
      return;
    }
    _isStartingByTap = true;
    final recorder = _ensureAudioRecorder();
    bool cannotStart() =>
        _audioRecorder != recorder ||
        !context.mounted ||
        holdRecordingNotifier.value;
    try {
      if (!await ensureMicrophonePermission(context, recorder)) return;
      if (cannotStart()) return;
      final encoder = PlatformInfos.isMobile
          ? AudioEncoder.aacLc
          : AudioEncoder.wav;

      final isSupported = await _isEncoderSupported(encoder);
      if (cannotStart()) return;
      if (!isSupported) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(L10n.of(context)!.audioEncoderNotSupportedMessage),
          ),
        );
        return;
      }

      final config = RecordConfig(encoder: encoder, numChannels: 1);
      final directory = await getTemporaryDirectory();
      if (cannotStart()) return;
      final extension = encoder == AudioEncoder.wav ? 'wav' : 'm4a';
      final path =
          '${directory.path}/voice_message_${DateTime.now().millisecondsSinceEpoch}.$extension';
      _recordedPath = path;
      _stoppedBeforeSend = false;
      await recordFile(recorder, config, path);
      if (_audioRecorder != recorder) return;
      if (!context.mounted || holdRecordingNotifier.value) {
        await discardRecordWeb();
        return;
      }
      if (_stoppedBeforeSend) return;

      recordDurationWebNotifier.value = 0;

      _startTimerWeb();
    } catch (e, stackTrace) {
      if (_audioRecorder != recorder) return;
      Logs().e('AudioMixin::onTapRecorderWeb: Failed to start', e, stackTrace);
      _resetTapRecording();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L10n.of(context)!.recordingCouldNotStart)),
        );
      }
      await discardRecordWeb();
    } finally {
      _isStartingByTap = false;
    }
  }

  Future<void> recordFile(
    AudioRecorder recorder,
    RecordConfig config,
    String path,
  ) {
    return recorder.start(config, path: path);
  }

  Future<bool> _isEncoderSupported(AudioEncoder encoder) async {
    final recorder = _audioRecorder;
    if (recorder == null) return false;
    final isSupported = await recorder.isEncoderSupported(encoder);

    if (!isSupported) {
      Logs().d(
        'AudioMixin: ${encoder.name} is not supported on this platform.',
      );

      for (final e in AudioEncoder.values) {
        if (await recorder.isEncoderSupported(e)) {
          Logs().d('AudioMixin: - ${e.name}');
        }
      }
    }

    return isSupported;
  }

  Future<String?> stopRecordWeb() async {
    final recorder = _audioRecorder;
    if (recorder == null) return null;
    try {
      final value = await recorder.isRecording();

      if (value == true) {
        final path = await recorder.stop() ?? _recordedPath;
        if (_audioRecorder == recorder) _resetTapRecording();
        return path;
      }
      if (_stoppedBeforeSend) {
        _resetTapRecording();
        return _recordedPath;
      }
    } catch (e) {
      debugPrint('Error checking recording status: $e');
    }
    return null;
  }

  /// Stops the recorder and drops the recorded file.
  Future<void> discardRecordWeb() async {
    final path = await stopRecordWeb() ?? _recordedPath;
    _recordedPath = null;
    await _deleteQuietly(path);
  }

  /// Reads the recorded file, deletes it, and wraps it as a voice message.
  Future<TwakeAudioFile?> createMatrixAudioFileFromPath({
    required String path,
    required Duration duration,
  }) async {
    final file = File(path);
    try {
      final formatDate = DateFormat("yyyy-MM-dd-HHmmss").format(DateTime.now());
      final isWav = path.endsWith('.wav');
      return TwakeAudioFile(
        name: 'voice_message_$formatDate.${isWav ? 'wav' : 'm4a'}',
        bytes: await file.readAsBytes(),
        mimeType: isWav ? 'audio/wav' : null,
        duration: duration.inMilliseconds,
      );
    } catch (e, stackTrace) {
      Logs().e(
        'AudioMixin::createMatrixAudioFileFromPath: Failed to read $path: $e',
      );
      Logs().e(
        'AudioMixin::createMatrixAudioFileFromPath: Stack trace: $stackTrace',
      );
      return null;
    } finally {
      if (_recordedPath == path) _recordedPath = null;
      await _deleteQuietly(path);
    }
  }

  List<int> convertWaveformWeb() {
    final step = _amplitudeTimelineWeb.length < waveCount
        ? 1
        : (_amplitudeTimelineWeb.length / waveCount).round();
    final waveform = <int>[];
    for (var i = 0; i < _amplitudeTimelineWeb.length; i += step) {
      waveform.add((_amplitudeTimelineWeb[i] / 100 * 1024).round());
    }

    return waveform;
  }

  int calculateWaveCountAuto({
    required int minWaves,
    required int maxWaves,
    required int durationInSeconds,
  }) {
    // Automatic breakpoints based on common audio message patterns
    switch (durationInSeconds) {
      case <= 0:
        return minWaves; // Invalid duration
      case <= 2:
        return minWaves;
      case > 2 && <= 10:
        // Short messages: use 20-40% of range
        final double progress = (durationInSeconds - 2) / 8; // 0-1 over 2-10s
        final int rangeSize = ((maxWaves - minWaves) * 0.4).round();
        return (minWaves + rangeSize * progress).round();
      case > 10 && <= 30:
        // Medium messages: use 40-70% of range
        final double progress =
            (durationInSeconds - 10) / 20; // 0-1 over 10-30s
        final int rangeStart = (minWaves + (maxWaves - minWaves) * 0.4).round();
        final int rangeSize = ((maxWaves - minWaves) * 0.3).round();
        return (rangeStart + rangeSize * progress).round();
      default:
        // Long messages: use 70-100% of range
        final double progress = min(
          1.0,
          (durationInSeconds - 30) / 90,
        ); // 0-1 over 30-120s
        final int rangeStart = (minWaves + (maxWaves - minWaves) * 0.7).round();
        final int rangeSize = ((maxWaves - minWaves) * 0.3).round();
        return (rangeStart + rangeSize * progress).round();
    }
  }

  List<int>? calculateWaveForm({
    required List<int>? eventWaveForm,
    required int waveCount,
  }) {
    // Handle edge cases
    if (eventWaveForm == null || eventWaveForm.isEmpty || waveCount <= 0) {
      return null;
    }
    if (waveCount == 1) return [eventWaveForm[eventWaveForm.length ~/ 2]];
    // If we need more data points than we have, generate fake data by repeating the waveform
    if (waveCount > eventWaveForm.length) {
      final List<int> result = [];
      for (int i = 0; i < waveCount; i++) {
        // Cycle through the original waveform to generate fake data
        final int value = eventWaveForm[i % eventWaveForm.length];
        result.add(value);
      }

      // Apply value clamping
      return result.map((i) => i == 0 ? 1 : (i > 1024 ? 1024 : i)).toList();
    }

    // Use interpolation-based sampling instead of insert/remove loops
    final List<int> result = [];
    final double step = (eventWaveForm.length - 1) / (waveCount - 1);

    for (int i = 0; i < waveCount; i++) {
      final double exactIndex = i * step;
      final int lowerIndex = exactIndex.floor();
      final int upperIndex = (lowerIndex + 1).clamp(
        0,
        eventWaveForm.length - 1,
      );

      int sampledValue;
      if (lowerIndex == upperIndex) {
        sampledValue = eventWaveForm[lowerIndex];
      } else {
        final double fraction = exactIndex - lowerIndex;
        final double interpolated =
            eventWaveForm[lowerIndex] * (1 - fraction) +
            eventWaveForm[upperIndex] * fraction;
        sampledValue = interpolated.round();
      }

      result.add(sampledValue);
    }

    // Apply the same value clamping as the original function
    return result.map((i) => i == 0 ? 1 : (i > 1024 ? 1024 : i)).toList();
  }

  List<double> calculateWaveHeight({
    required List<int> waveform,
    required double minHeight, // B
    required double maxHeight, // A
  }) {
    if (waveform.isEmpty) return [];

    final int rawMax = waveform.reduce((a, b) => a > b ? a : b);
    final int rawMin = waveform.reduce((a, b) => a < b ? a : b);

    // Avoid division by zero
    if (rawMax == rawMin) {
      return List<double>.filled(waveform.length, (maxHeight + minHeight) / 2);
    }

    return waveform.map((x) {
      final t = (x - rawMin) / (rawMax - rawMin);
      return minHeight + t * (maxHeight - minHeight);
    }).toList();
  }

  Future<void> preventActionWhileRecordingMobile({
    required BuildContext context,
  }) async {
    await showConfirmAlertDialog(
      context: context,
      title: L10n.of(context)!.recordingInProgress,
      message: L10n.of(context)!.pleaseFinishOrStopTheRecording,
      isArrangeActionButtonsVertical: true,
      // No button label is passed, so the close icon is the only control.
      showCloseButton: true,
    );
  }
}
