import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/scribe/entities/scribe_room.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/translation/translation_encryption_notice.dart';

const _encryptedGroup = ScribeRoom(
  isEncrypted: true,
  isDirect: false,
  scribeEnabled: true,
);

const _clearGroup = ScribeRoom(
  isEncrypted: false,
  isDirect: false,
  scribeEnabled: false,
);

void main() {
  late L10n l10n;

  setUpAll(() async {
    l10n = await L10n.delegate.load(const Locale('en'));
  });

  const notice = TranslationEncryptionNotice();

  test('an encrypted room names the workplace the text goes to', () {
    expect(
      notice.of(l10n, _encryptedGroup, host: 'alice.twake.example'),
      'Sent to alice.twake.example outside this chat’s end-to-end encryption',
    );
  });

  test('an encrypted room without a known workplace still warns', () {
    expect(
      notice.of(l10n, _encryptedGroup, host: null),
      'Sent outside the encryption',
    );
  });

  test('a room in the clear needs no notice', () {
    expect(notice.of(l10n, _clearGroup, host: 'alice.twake.example'), isNull);
  });
}
