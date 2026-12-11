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
    return PushruleEvaluator.fromRuleset(
      PushRuleSet(
        content: rules.content,
        override: rules.override
            ?.where((rule) => !rule.ruleId.startsWith(_pushOffRulePrefix))
            .toList(),
        room: rules.room,
        sender: rules.sender,
        underride: rules.underride,
      ),
    );
  }
}
