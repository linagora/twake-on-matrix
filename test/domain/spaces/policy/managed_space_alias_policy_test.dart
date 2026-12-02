import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/spaces/policy/managed_space_alias_policy.dart';

void main() {
  const policy = ManagedSpaceAliasPolicy();

  test('marks a Twake Space bridge alias as managed', () {
    expect(policy.isManaged('#twake-space-42:example.org'), isTrue);
    expect(policy.isManaged('#twake-space-42-general:example.org'), isTrue);
  });

  test('leaves other aliases and no alias unmanaged', () {
    expect(policy.isManaged('#team:example.org'), isFalse);
    expect(policy.isManaged(''), isFalse);
    expect(policy.isManaged(null), isFalse);
  });
}
