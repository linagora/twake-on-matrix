import 'dart:async';

import 'package:async/async.dart';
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
  bool isReadFailing = false;
  bool isRuleRefused = false;
  bool isPublishFailing = false;
  bool isPresetSaveFailing = false;
  Exception? unexpectedPublishFailure;
  Exception? unexpectedPresetFailure;
  final refusedRules = <bool>{};
  final refusedPresets = <StatusPreset>{};
  final refusedMessages = <String?>{};
  final droppedMessages = <String?>{};
  bool isHoldingCalls = false;
  final held = <({bool isRead, Completer<void> gate})>[];
  OwnStatusPublishResult publishResult = const OwnStatusPublishResult.sent();
  Completer<void>? readGate;
  Completer<void>? ruleGate;
  Completer<void>? presetGate;
  Completer<void>? publishGate;
  final calls = <String>[];
  var readCount = 0;
  final changes = StreamController<void>.broadcast();

  @override
  bool isDoNotDisturbOn;

  @override
  Stream<void> watchChanges() => StreamGroup.merge([changes.stream]);

  @override
  Stream<bool> watchDoNotDisturb() => Stream.value(isDoNotDisturbOn);

  @override
  Future<String?> readStatusMessage() async {
    readCount++;
    final current = message;
    await readGate?.future;
    if (isHoldingCalls) await _hold(isRead: true);
    if (isReadFailing) throw OwnStatusReadException('could not read $current');
    return current;
  }

  @override
  Future<StatusPreset> readPreset() async => preset;

  @override
  Future<void> savePreset(StatusPreset preset) async {
    await presetGate?.future;
    if (unexpectedPresetFailure case final failure?) throw failure;
    if (isPresetSaveFailing || refusedPresets.contains(preset)) {
      throw OwnStatusSaveException('refused ${preset.name}');
    }
    calls.add('preset ${preset.name}');
    this.preset = preset;
  }

  @override
  Future<void> setDoNotDisturb(bool isOn) async {
    await ruleGate?.future;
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
    if (isHoldingCalls) await _hold(isRead: false);
    _refusePublish(status);
    if (droppedMessages.contains(status.message)) {
      return const OwnStatusPublishResult.dropped();
    }
    if (publishResult is OwnStatusSent) message = status.message;
    return publishResult;
  }

  void _refusePublish(OwnStatus status) {
    if (isPublishFailing || refusedMessages.contains(status.message)) {
      throw const OwnStatusPublishException('offline');
    }
    if (unexpectedPublishFailure case final failure?) throw failure;
  }

  Future<void> _hold({required bool isRead}) {
    final gate = Completer<void>();
    held.add((isRead: isRead, gate: gate));
    return gate.future;
  }
}
