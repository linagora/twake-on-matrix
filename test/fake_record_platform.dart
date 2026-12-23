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
  double amplitude = -20;

  Duration ioDelay = Duration.zero;

  Future<void> _slow() async {
    if (ioDelay == Duration.zero) return;
    await Zone.root.run(() => Future<void>.delayed(ioDelay));
  }

  late final Map<Symbol, Object? Function(Invocation)> _answers = {
    #create: (_) => Future<void>.value(),
    #start: _start,
    #stop: (_) => _stop(),
    #cancel: (_) => _cancel(),
    #dispose: (_) => _dispose(),
    #isRecording: (_) => _isRecording(),
    #hasPermission: (_) => _hasPermission(),
    #isEncoderSupported: (_) => _isEncoderSupported(),
    #getAmplitude: (_) =>
        Future<Amplitude>.value(Amplitude(current: amplitude, max: 0)),
    #onStateChanged: (_) => _states.stream,
  };

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      (_answers[invocation.memberName] ?? super.noSuchMethod)(invocation);

  void interrupt() => _states.add(RecordState.pause);

  Future<void> _start(Invocation invocation) async {
    final error = startError;
    if (error != null) throw error;
    await startGate?.future;
    starts++;
    final file = invocation.namedArguments[#path] as String;
    File(file).writeAsBytesSync(wavBytes);
    path = file;
    recording = true;
    _states.add(RecordState.record);
  }

  Future<String?> _stop() async {
    await _slow();
    if (!recording) return null;
    recording = false;
    _states.add(RecordState.stop);
    return path;
  }

  Future<void> _cancel() async {
    recording = false;
    final current = path;
    if (current != null && File(current).existsSync()) {
      File(current).deleteSync();
    }
  }

  Future<void> _dispose() async {
    await _slow();
    recording = false;
    disposed = true;
  }

  Future<bool> _isRecording() async {
    await _slow();
    return recording;
  }

  Future<bool> _hasPermission() async {
    permissionRequests++;
    await permissionGate?.future;
    return true;
  }

  Future<bool> _isEncoderSupported() async {
    await encoderGate?.future;
    return encoderSupported;
  }
}

class FakePathProvider extends PathProviderPlatform {
  FakePathProvider(this.directory);

  final Directory directory;
  Completer<void>? gate;

  @override
  Future<String?> getTemporaryPath() async {
    await gate?.future;
    return directory.path;
  }
}
