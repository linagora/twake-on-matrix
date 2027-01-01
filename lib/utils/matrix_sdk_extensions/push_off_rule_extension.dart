import 'package:matrix/matrix.dart';

const String _pushOffRulePrefix = 'app.twake.chat.push_off.';

String pushOffRuleId(String roomId) => '$_pushOffRulePrefix$roomId';

extension PushOffRuleExtension on Client {
  bool hasEnabledPushOffRule(String roomId) =>
      globalPushRules?.override?.any(
        (rule) => rule.enabled && rule.ruleId == pushOffRuleId(roomId),
      ) ??
      false;

  PushruleEvaluator get inAppPushruleEvaluator {
    final rules = globalPushRules;
    if (rules == null) return pushruleEvaluator;
    return PushruleEvaluator.fromRuleset(rules.withoutPushOff);
  }
}

extension PushOffRuleSetExtension on PushRuleSet {
  Set<String> get pushOffRoomIds => {
    for (final rule in this.override ?? const <PushRule>[])
      if (rule.enabled && rule.ruleId.startsWith(_pushOffRulePrefix))
        rule.ruleId.substring(_pushOffRulePrefix.length),
  };

  PushRuleSet get withoutPushOff => PushRuleSet(
    content: content,
    override: this.override
        ?.where((rule) => !rule.ruleId.startsWith(_pushOffRulePrefix))
        .toList(),
    room: room,
    sender: sender,
    underride: underride,
  );
}
