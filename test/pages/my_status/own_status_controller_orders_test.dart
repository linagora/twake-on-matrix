import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/domain/presence/entities/own_status.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/domain/presence/exceptions/own_status_exception.dart';
import 'package:twake_chat/pages/my_status/providers/own_status_controller.dart';

import '../../domain/presence/fake_own_status_repository.dart';

enum Step { change, save, failingSave, droppedSave }

typedef HeldCall = ({bool isRead, Completer<void> gate});

enum ReleaseOrder {
  oldestFirst,
  newestFirst,
  readsFirst,
  publishesFirst;

  HeldCall pick(List<HeldCall> waiting) {
    final wanted = switch (this) {
      readsFirst => waiting.where((call) => call.isRead),
      publishesFirst => waiting.where((call) => !call.isRead),
      oldestFirst || newestFirst => waiting,
    };
    final candidates = wanted.isEmpty ? waiting : wanted.toList();
    return this == newestFirst ? candidates.last : candidates.first;
  }
}

typedef Scenario = ({
  List<Step> script,
  ReleaseOrder order,
  bool changesDuringFirstRead,
  bool leavesEarly,
});

class OrderRun {
  OrderRun(this.order);

  static Future<void> play(Scenario scenario) async {
    final run = OrderRun(scenario.order);
    await run.load(changesDuringFirstRead: scenario.changesDuringFirstRead);
    for (final (index, step) in scenario.script.indexed) {
      await run.apply(step, '${step.name} $index');
    }
    await run.finish(leavesEarly: scenario.leavesEarly);
  }

  final ReleaseOrder order;
  final provider = ownStatusControllerProvider('@alice:s');
  final repository = FakeOwnStatusRepository(message: 'Start')
    ..isHoldingCalls = true;
  late final container = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      ownStatusRepositoryProvider('@alice:s').overrideWithValue(repository),
    ],
  );
  final serverTexts = <String?>{'Start'};
  final savesRunning = <String>[];
  final saves = <Future<Object?>>[];
  var hasLeft = false;

  OwnStatus get shown => container.read(provider).requireValue;

  OwnStatus get onServer =>
      OwnStatus(preset: repository.preset, message: repository.message);

  Future<void> load({required bool changesDuringFirstRead}) async {
    container.listen(provider, (_, _) {});
    await pumpEventQueue();
    if (changesDuringFirstRead) changeOnServer('Web');
    await releaseAll();
    await container.read(provider.future);
    expect(shown, onServer);
  }

  Future<void> apply(Step step, String text) async {
    switch (step) {
      case Step.change:
        changeOnServer(text);
      case Step.save:
        save(text);
      case Step.failingSave:
        repository.refusedMessages.add(text);
        save(text);
      case Step.droppedSave:
        repository.droppedMessages.add(text);
        save(text);
    }
    await settle();
  }

  Future<void> finish({required bool leavesEarly}) async {
    if (leavesEarly) leave();
    await releaseAll();
    final failures = (await Future.wait(saves)).nonNulls;
    expect(failures, everyElement(isA<OwnStatusPublishException>()));
    if (!leavesEarly) expect(shown, onServer);
  }

  void leave() {
    hasLeft = true;
    container.dispose();
  }

  void changeOnServer(String text) {
    repository.message = text;
    repository.changes.add(null);
  }

  void save(String text) {
    final saving = container
        .read(provider.notifier)
        .save(
          OwnStatus(preset: StatusPreset.away, message: text),
          onAccepted: () => savesRunning.add(text),
        );
    saves.add(
      saving.then<Object?>(
        (_) => ended(text),
        onError: (Object error) => failed(text, error),
      ),
    );
  }

  Object? ended(String text) {
    savesRunning.remove(text);
    return null;
  }

  Object failed(String text, Object error) {
    ended(text);
    serverTexts.add(repository.message);
    if (!hasLeft) expect(serverTexts, contains(shown.message));
    return error;
  }

  Future<void> releaseAll() async {
    await settle();
    for (var next = nextHeld(); next != null; next = nextHeld()) {
      next.gate.complete();
      await settle();
    }
  }

  HeldCall? nextHeld() {
    final waiting = repository.held
        .where((call) => !call.gate.isCompleted)
        .toList();
    return waiting.isEmpty ? null : order.pick(waiting);
  }

  Future<void> settle() async {
    await pumpEventQueue();
    serverTexts.add(repository.message);
    final isSaveShown = !hasLeft && savesRunning.isNotEmpty;
    if (isSaveShown) expect(shown.message, savesRunning.last);
  }
}

void main() {
  for (final scenario in _scripts(3).expand(_withOrders)) {
    test(
      'keeps the shown status true to the server: '
      '${scenario.script.map((step) => step.name).join(', ')}, '
      '${scenario.order.name}, '
      'change during first read ${scenario.changesDuringFirstRead}, '
      'account left ${scenario.leavesEarly}',
      () => OrderRun.play(scenario),
    );
  }
}

List<List<Step>> _scripts(int length) => length == 0
    ? [[]]
    : [
        for (final start in _scripts(length - 1))
          for (final step in Step.values) [...start, step],
      ];

Iterable<Scenario> _withOrders(List<Step> script) =>
    ReleaseOrder.values.expand((order) => _withFlags(script, order));

List<Scenario> _withFlags(List<Step> script, ReleaseOrder order) => [
  for (final changesDuringFirstRead in const [false, true])
    for (final leavesEarly in const [false, true])
      (
        script: script,
        order: order,
        changesDuringFirstRead: changesDuringFirstRead,
        leavesEarly: leavesEarly,
      ),
];
