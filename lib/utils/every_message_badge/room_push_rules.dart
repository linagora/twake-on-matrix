import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/model/thread/thread_unread.dart';

/// What the server would count for an event of a room with [PushRuleSet]. The
/// SDK evaluator differs from it on two points, handled here: the number of
/// members, unknown when they are loaded lazily, and the names in the text.
class RoomPushRules {
  RoomPushRules(Room room, PushRuleSet rules)
    : _rules = rules,
      _joinedMembers = room.summary.mJoinedMemberCount;

  /// Skipped for an event with `m.mentions`, which tells who it mentions.
  static const _textMentionRuleIds = {
    '.m.rule.contains_display_name',
    '.m.rule.contains_user_name',
    '.m.rule.roomnotif',
  };

  static final _memberCountPattern = RegExp(r'^(==|<=|>=|<|>)?(\d+)$');

  final PushRuleSet _rules;
  final int? _joinedMembers;

  late final PushruleEvaluator _evaluator = _evaluatorOf((_) => true);

  late final PushruleEvaluator _evaluatorOfListedMentions = _evaluatorOf(
    (rule) => !_textMentionRuleIds.contains(rule.ruleId),
  );

  ThreadCounts countsOf(Event event) {
    final actions = event.content.containsKey('m.mentions')
        ? _evaluatorOfListedMentions.match(event)
        : _evaluator.match(event);
    return (
      notificationCount: actions.notify ? 1 : 0,
      highlightCount: actions.notify && actions.highlight ? 1 : 0,
    );
  }

  PushruleEvaluator _evaluatorOf(bool Function(PushRule rule) applies) {
    List<PushRule> kept(List<PushRule>? rules) => [
      for (final rule in rules ?? const <PushRule>[])
        if (applies(rule)) ?_withMembersCounted(rule),
    ];
    return PushruleEvaluator.fromRuleset(
      PushRuleSet(
        content: kept(_rules.content),
        override: kept(_rules.override),
        room: _rules.room,
        sender: _rules.sender,
        underride: kept(_rules.underride),
      ),
    );
  }

  /// [rule] without its conditions on the number of members, or null when one
  /// of them fails.
  PushRule? _withMembersCounted(PushRule rule) {
    final conditions = rule.conditions ?? const <PushCondition>[];
    if (conditions.any((it) => _matchesMembers(it) == false)) return null;
    return PushRule(
      actions: rule.actions,
      conditions: conditions
          .where((it) => _matchesMembers(it) == null)
          .toList(),
      default$: rule.default$,
      enabled: rule.enabled,
      pattern: rule.pattern,
      ruleId: rule.ruleId,
    );
  }

  /// Null when [condition] is not about the members, or their number unknown.
  bool? _matchesMembers(PushCondition condition) {
    final joined = _joinedMembers;
    if (joined == null ||
        condition.kind != PushRuleConditions.roomMemberCount.name) {
      return null;
    }
    final match = _memberCountPattern.firstMatch(condition.is$ ?? '');
    if (match == null) return null;
    final count = int.parse(match.group(2)!);
    return switch (match.group(1)) {
      '<' => joined < count,
      '>' => joined > count,
      '<=' => joined <= count,
      '>=' => joined >= count,
      _ => joined == count,
    };
  }
}
