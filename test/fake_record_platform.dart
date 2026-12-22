import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:record/record.dart';

class FakeRecordPlatform extends RecordPlatform {
  final _states = StreamController<RecordState>.broadcast();
  final wavBytes = Uint8List.fromList(List.generate(64, (i) => i));

  String? path;
  int starts = 0;
  int permissionRequests = 0;
  Completer<void>? permissionGate;
  Completer<void>? encoderGate;
  Completer<void>? startGate;
  Object? startError;
  bool encoderSupported = true;
  bool recording = false;
  bool disposed = false;

  Duration ioDelay = Duration.zero;

  Future<void> _slow() async {
    if (ioDelay == Duration.zero) return;
    await Zone.root.run(() => Future<void>.delayed(ioDelay));
  }

  @override
  Future<void> create(String recorderId) async {}

  @override
  Future<void> start(
    String recorderId,
    RecordConfig config, {
    required String path,
  }) async {
    final error = startError;
    if (error != null) throw error;
    await startGate?.future;
    starts++;
    File(path).writeAsBytesSync(wavBytes);
    this.path = path;
    recording = true;
    _states.add(RecordState.record);
  }

  @override
  Future<String?> stop(String recorderId) async {
    await _slow();
    if (!recording) return null;
    recording = false;
    _states.add(RecordState.stop);
    return path;
  }

  @override
  Future<void> cancel(String recorderId) async {
    recording = false;
    final current = path;
    if (current != null && File(current).existsSync()) {
      File(current).deleteSync();
    }
  }

  @override
  Future<void> dispose(String recorderId) async {
    await _slow();
    recording = false;
    disposed = true;
  }

  @override
  Future<bool> isRecording(String recorderId) async {
    await _slow();
    return recording;
  }

  @override
  Future<bool> isPaused(String recorderId) async => false;

  @override
  Future<bool> hasPermission(String recorderId, {bool request = true}) async {
    permissionRequests++;
    await permissionGate?.future;
    return true;
  }

  @override
  Future<bool> isEncoderSupported(
    String recorderId,
    AudioEncoder encoder,
  ) async {
    await encoderGate?.future;
    return encoderSupported;
  }

  @override
  Future<Amplitude> getAmplitude(String recorderId) async =>
      Amplitude(current: -20, max: 0);

  @override
  Future<List<InputDevice>> listInputDevices(String recorderId) async => [];

  @override
  Future<void> pause(String recorderId) async {}

  void interrupt() => _states.add(RecordState.pause);

  @override
  Future<void> resume(String recorderId) async {}

  @override
  Future<Stream<Uint8List>> startStream(
    String recorderId,
    RecordConfig config,
  ) => throw UnimplementedError();

  @override
  Stream<RecordState> onStateChanged(String recorderId) => _states.stream;
}

class FakePathProvider extends PathProviderPlatform {
  FakePathProvider(this.path);

  final String path;

  @override
  Future<String?> getTemporaryPath() async => path;
}
