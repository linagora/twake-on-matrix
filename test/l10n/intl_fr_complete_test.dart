import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The messages of an .arb file: every key but the `@` metadata.
Set<String> _messages(String path) =>
    (jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>).keys
        .where((key) => !key.startsWith('@'))
        .toSet();

void main() {
  test('every English text of the app has a French translation', () {
    final english = _messages('assets/l10n/intl_en.arb');
    final french = _messages('assets/l10n/intl_fr.arb');

    final missing = english.difference(french).toList()..sort();

    expect(
      missing,
      isEmpty,
      reason:
          '${missing.length} keys of intl_en.arb missing in intl_fr.arb:\n'
          '${missing.join('\n')}',
    );
  });
}
