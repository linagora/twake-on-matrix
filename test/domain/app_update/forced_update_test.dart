import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/app_update/forced_update.dart';

void main() {
  const forced = <(String, String)>[
    ('3.0.0', '3.1.0'),
    ('3.0.5', '3.1.0'),
    ('2.26.1', '3.0.0'),
    ('3.0.0', '4.0.0'),
    ('3.0.0+2330', '3.1.0'),
    ('3.9.0', '4.0.0'), // the major went up while the minor went down
  ];
  const notForced = <(String, String)>[
    ('3.0.0', '3.0.1'),
    ('3.1.0', '3.1.0'),
    ('3.2.0', '3.1.0'), // store older, e.g. a TestFlight build
    ('3.0.1-nightly.202612110000', '3.0.9'),
    ('4.0.0', '3.9.0'), // the minor is higher, the major is lower
  ];
  const unparseable = <(String, String)>[
    ('3.0.0', ''),
    ('3.0.0', 'abc'),
    ('3.0.0', '3'),
    ('', '3.1.0'),
    ('abc', '3.1.0'),
    ('3', '3.1.0'),
    ('3.0.0', '3.1.garbage'),
    ('3.0.0', '3.1.'),
  ];

  for (final (installed, store) in forced) {
    test('installed $installed, store $store: update is forced', () {
      expect(isUpdateForced(installed: installed, store: store), isTrue);
    });
  }

  for (final (installed, store) in notForced) {
    test('installed $installed, store $store: update is not forced', () {
      expect(isUpdateForced(installed: installed, store: store), isFalse);
    });
  }

  for (final (installed, store) in unparseable) {
    test('installed "$installed", store "$store": never blocks', () {
      expect(isUpdateForced(installed: installed, store: store), isFalse);
    });
  }
}
