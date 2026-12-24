import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/exceptions/own_status_exception.dart';
import 'package:twake_chat/domain/presence/usecases/load_own_status_usecase.dart';
import 'package:twake_chat/domain/presence/usecases/save_own_status_usecase.dart';

import '../fake_own_status_repository.dart';

void main() {
  late FakeOwnStatusRepository repository;
  OwnStatus? accepted;

  const available = OwnStatus(preset: StatusPreset.available, message: 'Lunch');
  const doNotDisturb = OwnStatus(
    preset: StatusPreset.doNotDisturb,
    message: 'Lunch',
  );
  const doNotDisturbSaved = [
    'rule true',
    'preset doNotDisturb',
    'publish doNotDisturb Lunch',
  ];

  Future<OwnStatusPublishResult> save(
    OwnStatus draft, {
    OwnStatus previous = available,
  }) => SaveOwnStatusUseCase(repository).execute(
    previous: previous,
    draft: draft,
    onAccepted: (status) => accepted = status,
  );

  Future<void> expectSaveFails<T extends OwnStatusException>(
    OwnStatus draft, {
    OwnStatus previous = available,
    Object? cause = anything,
  }) => expectLater(
    save(draft, previous: previous),
    throwsA(isA<T>().having((e) => e.cause, 'cause', cause)),
  );

  setUp(() {
    repository = FakeOwnStatusRepository();
    accepted = null;
  });

  test('a new status is cut to 60 characters and trimmed', () async {
    await save(available.copyWith(message: '  ${'é' * 70}  '));

    expect(accepted!.message, 'é' * 60);
  });

  test('a blank status is cleared', () async {
    await save(available.copyWith(message: '   '));

    expect(accepted!.message, isNull);
  });

  test('an untouched long status from another client stays whole', () async {
    final long = available.copyWith(message: 'x' * 90);

    await save(long.copyWith(preset: StatusPreset.away), previous: long);

    expect(accepted!.message, 'x' * 90);
  });

  test('switching the preset keeps the text and leaves the rule', () async {
    await save(available.copyWith(preset: StatusPreset.onHoliday));

    expect(repository.calls, ['preset onHoliday', 'publish onHoliday Lunch']);
  });

  test('clearing applies the drafted preset', () async {
    await save(const OwnStatus(preset: StatusPreset.away));

    expect(repository.calls, ['preset away', 'publish away null']);
  });

  test('Do not disturb writes the rule before anything else', () async {
    await save(doNotDisturb);

    expect(repository.calls, doNotDisturbSaved);
  });

  for (final isOn in [true, false]) {
    test('another preset turns Do not disturb off when the synced rule is '
        '${isOn ? 'on' : 'not on yet'}', () async {
      repository.isDoNotDisturbOn = isOn;

      await save(available, previous: doNotDisturb);

      expect(repository.calls.first, 'rule false');
    });
  }

  test('a refused rule saves nothing', () async {
    repository.isRuleRefused = true;

    await expectSaveFails<DoNotDisturbRuleException>(doNotDisturb);

    expect(repository.calls, isEmpty);
    expect(accepted, isNull);
  });

  test('a refused preset puts the rule back and saves nothing', () async {
    repository.isPresetSaveFailing = true;

    await expectSaveFails<OwnStatusSaveException>(doNotDisturb);

    expect(repository.calls, ['rule true', 'rule false']);
    expect(repository.isDoNotDisturbOn, isFalse);
    expect(accepted, isNull);
  });

  test('a refused preset turns back off a rule it turned on for a shown '
      'Do not disturb', () async {
    repository.isPresetSaveFailing = true;

    await expectSaveFails<OwnStatusSaveException>(
      doNotDisturb,
      previous: doNotDisturb,
    );

    expect(repository.calls, ['rule true', 'rule false']);
  });

  test('a refused preset leaves an untouched rule alone', () async {
    repository.isPresetSaveFailing = true;

    await expectSaveFails<OwnStatusSaveException>(
      available.copyWith(preset: StatusPreset.away),
    );

    expect(repository.calls, isEmpty);
  });

  test('the status is accepted before the server answers', () async {
    repository.publishGate = Completer<void>();

    final saving = save(available.copyWith(message: 'New'));
    await pumpEventQueue();

    expect(accepted?.message, 'New');
    repository.publishGate!.complete();
    await saving;
  });

  test('a refused preset whose rule cannot be put back reports the save '
      'failure caused by the rule', () async {
    repository
      ..isPresetSaveFailing = true
      ..refusedRules.add(false);

    await expectSaveFails<OwnStatusSaveException>(
      doNotDisturb,
      cause: isA<DoNotDisturbRuleException>(),
    );
  });

  for (final result in const [
    OwnStatusPublishResult.sent(),
    OwnStatusPublishResult.dropped(),
  ]) {
    test('tells the caller the status was $result', () async {
      repository.publishResult = result;

      expect(await save(available.copyWith(message: 'New')), result);
    });
  }

  test('a dropped status undoes nothing', () async {
    repository.publishResult = const OwnStatusPublishResult.dropped();

    await save(doNotDisturb);

    expect(repository.calls, doNotDisturbSaved);
  });

  test('a failed publish puts back the preset and the rule, then reaches the '
      'caller', () async {
    repository
      ..message = 'Lunch'
      ..isPublishFailing = true;

    await expectSaveFails<OwnStatusPublishException>(
      doNotDisturb.copyWith(message: 'New'),
      cause: 'offline',
    );

    expect(accepted?.message, 'New');
    expect(repository.calls, [
      'rule true',
      'preset doNotDisturb',
      'publish doNotDisturb New',
      'preset available',
      'rule false',
    ]);
    expect(
      await LoadOwnStatusUseCase(repository).execute(),
      const OwnStatus(preset: StatusPreset.available, message: 'Lunch'),
    );
  });

  test('a failed publish puts the rule back to what it was before the '
      'save', () async {
    repository
      ..isDoNotDisturbOn = true
      ..isPublishFailing = true;

    await expectSaveFails<OwnStatusPublishException>(doNotDisturb);

    expect(repository.calls, [...doNotDisturbSaved, 'preset available']);
    expect(repository.isDoNotDisturbOn, isTrue);
  });

  test('a failed publish puts back the stored preset, not the Do not disturb '
      'shown over it', () async {
    repository
      ..preset = StatusPreset.offline
      ..isDoNotDisturbOn = true
      ..isPublishFailing = true;

    await expectSaveFails<OwnStatusPublishException>(
      doNotDisturb.copyWith(message: 'New'),
      previous: doNotDisturb,
    );

    expect(repository.preset, StatusPreset.offline);
  });

  test('a failed publish turns back on the rule it turned off', () async {
    repository
      ..isDoNotDisturbOn = true
      ..isPublishFailing = true;

    await expectSaveFails<OwnStatusPublishException>(
      available,
      previous: doNotDisturb,
    );

    expect(repository.calls.where((call) => call.startsWith('rule')), [
      'rule false',
      'rule true',
    ]);
  });

  test('a failed publish still puts the rule back when the preset cannot be '
      'put back, and reports what the undo hit', () async {
    repository
      ..isPublishFailing = true
      ..refusedPresets.add(StatusPreset.available);

    await expectSaveFails<OwnStatusPublishException>(
      doNotDisturb,
      cause: isA<OwnStatusSaveException>(),
    );

    expect(repository.calls.last, 'rule false');
    expect(repository.isDoNotDisturbOn, isFalse);
  });

  test('a failed publish whose undo fails twice reports the first undo '
      'failure', () async {
    repository
      ..isPublishFailing = true
      ..refusedPresets.add(StatusPreset.available)
      ..refusedRules.add(false);

    await expectSaveFails<OwnStatusPublishException>(
      doNotDisturb,
      cause: isA<OwnStatusSaveException>(),
    );
  });

  test('a failed publish whose rule cannot be put back reports the rule '
      'failure as its cause', () async {
    repository
      ..isPublishFailing = true
      ..refusedRules.add(false);

    await expectSaveFails<OwnStatusPublishException>(
      doNotDisturb,
      cause: isA<DoNotDisturbRuleException>(),
    );

    expect(repository.preset, StatusPreset.available);
  });

  group('the rule write for each shown preset and rule', () {
    for (final (shown, isOn, draft, rule) in const [
      (StatusPreset.available, false, StatusPreset.away, null),
      (StatusPreset.available, false, StatusPreset.doNotDisturb, true),
      (StatusPreset.available, true, StatusPreset.away, false),
      (StatusPreset.available, true, StatusPreset.doNotDisturb, true),
      (StatusPreset.doNotDisturb, false, StatusPreset.away, false),
      (StatusPreset.doNotDisturb, false, StatusPreset.doNotDisturb, true),
      (StatusPreset.doNotDisturb, true, StatusPreset.away, false),
      (StatusPreset.doNotDisturb, true, StatusPreset.doNotDisturb, null),
    ]) {
      test('shown ${shown.name}, rule on $isOn, saved ${draft.name}: '
          '${rule == null ? 'no write' : 'writes $rule'}', () async {
        repository.isDoNotDisturbOn = isOn;

        await save(
          available.copyWith(preset: draft),
          previous: available.copyWith(preset: shown),
        );

        expect(repository.calls.where((call) => call.startsWith('rule')), [
          if (rule != null) 'rule $rule',
        ]);
      });
    }
  });
}
