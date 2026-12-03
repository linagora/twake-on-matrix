import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/seen_by/entities/read_receipt.dart';
import 'package:twake_chat/domain/seen_by/policy/message_readers_policy.dart';

typedef _PolicyCase = ({
  String name,
  String eventId,
  List<ReadReceipt> receiptsInScope,
  Set<String> excludedUserIds,
  List<(String, String, int)> expected,
});

class _PolicyCases {
  static const newest = r'$newest';
  static const newer = r'$newer';
  static const target = r'$target';
  static const older = r'$older';
  static const unknown = r'$unknown';
  static const eventIdsNewestFirst = [newest, newer, target, older];

  static DateTime t(int minute) => DateTime.utc(2026, 11, 30, 10, minute);

  static ReadReceipt receipt(String userId, String eventId, [int minute = 1]) =>
      ReadReceipt(userId: userId, eventId: eventId, readAt: t(minute));

  static List<ReadReceipt> readersOf(_PolicyCase policyCase) =>
      const MessageReadersPolicy().readersOf(
        eventId: policyCase.eventId,
        eventIdsNewestFirst: eventIdsNewestFirst,
        receiptsInScope: policyCase.receiptsInScope,
        excludedUserIds: policyCase.excludedUserIds,
      );

  static List<(String, String, int)> rows(List<ReadReceipt> result) =>
      result.map((r) => (r.userId, r.eventId, r.readAt.minute)).toList();

  static final List<_PolicyCase> all = [
    (
      name: 'a receipt on the message counts',
      eventId: target,
      receiptsInScope: [receipt('@a', target)],
      excludedUserIds: const {},
      expected: [('@a', target, 1)],
    ),
    (
      name: 'a receipt on a newer event counts',
      eventId: target,
      receiptsInScope: [receipt('@a', newest)],
      excludedUserIds: const {},
      expected: [('@a', newest, 1)],
    ),
    (
      name: 'a receipt on an older event does not count',
      eventId: target,
      receiptsInScope: [receipt('@a', older)],
      excludedUserIds: const {},
      expected: const [],
    ),
    (
      name: 'excluded users are left out',
      eventId: target,
      receiptsInScope: [receipt('@sender', newest), receipt('@a', target)],
      excludedUserIds: const {'@sender'},
      expected: [('@a', target, 1)],
    ),
    (
      name: 'one row per user, the newest covering receipt',
      eventId: target,
      receiptsInScope: [
        receipt('@a', target, 1),
        receipt('@a', newest, 5),
        receipt('@a', older, 9),
      ],
      excludedUserIds: const {},
      expected: [('@a', newest, 5)],
    ),
    (
      name: 'newest read first, then by user id',
      eventId: target,
      receiptsInScope: [
        receipt('@b', target, 1),
        receipt('@a', newer, 3),
        receipt('@c', newest, 3),
      ],
      excludedUserIds: const {},
      expected: [('@a', newer, 3), ('@c', newest, 3), ('@b', target, 1)],
    ),
    (
      name: 'outside the stored list only exact receipts count',
      eventId: unknown,
      receiptsInScope: [receipt('@a', unknown), receipt('@b', newest)],
      excludedUserIds: const {},
      expected: [('@a', unknown, 1)],
    ),
  ];
}

void main() {
  for (final policyCase in _PolicyCases.all) {
    test(policyCase.name, () {
      expect(
        _PolicyCases.rows(_PolicyCases.readersOf(policyCase)),
        policyCase.expected,
      );
    });
  }
}
