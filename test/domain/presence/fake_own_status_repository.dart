import 'dart:async';

import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/exceptions/own_status_exception.dart';
import 'package:twake_chat/domain/presence/repositories/own_status_repository.dart';

class FakeOwnStatusRepository implements OwnStatusRepository {
  FakeOwnStatusRepository({
    this.message,
    this.preset = StatusPreset.available,
    this.isDoNotDisturbOn = false,
  });

  String? message;
  StatusPreset preset;
  bool isRuleRefused = false;
  bool isReadFailing = false;
  bool isPublishFailing = false;
  bool isPresetSaveFailing = false;
  final refusedRules = <bool>{};
  final refusedPresets = <StatusPreset>{};
  OwnStatusPublishResult publishResult = const OwnStatusPublishResult.sent();
  Completer<void>? publishGate;
  final calls = <String>[];
  final changes = StreamController<void>.broadcast();

  @override
  bool isDoNotDisturbOn;

  @override
  Stream<void> watchChanges() => changes.stream;

  @override
  Stream<bool> watchDoNotDisturb() => Stream.value(isDoNotDisturbOn);

  @override
  Future<String?> readStatusMessage() async {
    if (isReadFailing) throw const OwnStatusReadException('offline');
    return message;
  }

  @override
  Future<StatusPreset> readPreset() async => preset;

  @override
  Future<void> savePreset(StatusPreset preset) async {
    if (isPresetSaveFailing || refusedPresets.contains(preset)) {
      throw OwnStatusSaveException('refused ${preset.name}');
    }
    calls.add('preset ${preset.name}');
    this.preset = preset;
  }

  @override
  Future<void> setDoNotDisturb(bool isOn) async {
    if (isRuleRefused || refusedRules.contains(isOn)) {
      throw DoNotDisturbRuleException('refused $isOn');
    }
    calls.add('rule $isOn');
    isDoNotDisturbOn = isOn;
  }

  @override
  Future<OwnStatusPublishResult> publish(OwnStatus status) async {
    calls.add('publish ${status.preset.name} ${status.message}');
    await publishGate?.future;
    if (isPublishFailing) throw const OwnStatusPublishException('offline');
    if (publishResult is OwnStatusSent) message = status.message;
    return publishResult;
  }
}
