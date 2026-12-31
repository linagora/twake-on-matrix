import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/policy/sso_homeserver_policy.dart';

DriveIdToken _token({String? workplaceFqdn, String? subject, String? email}) =>
    DriveIdToken(
      value: 't',
      expiresAt: DateTime.utc(2030),
      workplaceFqdn: workplaceFqdn,
      subject: subject,
      email: email,
    );

void main() {
  const policy = SsoHomeserverPolicy();

  group('SsoHomeserverPolicy.takes', () {
    final alice = _token(workplaceFqdn: 'alice.twake.example');

    test('the homeserver of the domain of the workplace', () {
      expect(
        policy.takes(Uri.parse('https://matrix.twake.example'), alice),
        isTrue,
      );
    });

    test('the homeserver of the domain of an address of the token', () {
      final homeserver = Uri.parse('https://matrix.acme.example/');

      expect(
        policy.takes(homeserver, _token(subject: 'alice@acme.example')),
        isTrue,
      );
      expect(
        policy.takes(homeserver, _token(email: 'alice@ACME.example')),
        isTrue,
      );
    });

    test('the homeserver of the domain of the address of a member of an '
        'organization, not the one of the domain of their workplace', () {
      final bob = _token(
        workplaceFqdn: 'bob.twake.example',
        email: 'bob@acme.example',
      );

      expect(
        policy.takes(Uri.parse('https://matrix.acme.example'), bob),
        isTrue,
      );
      expect(
        policy.takes(Uri.parse('https://matrix.twake.example'), bob),
        isFalse,
      );
    });

    test('the addresses of the token agree whatever their case', () {
      expect(
        policy.takes(
          Uri.parse('https://matrix.acme.example'),
          _token(email: 'bob@acme.example', subject: 'Bob@ACME.example'),
        ),
        isTrue,
      );
    });

    test('the domain of the email next to a subject that is a user id', () {
      expect(
        policy.takes(
          Uri.parse('https://matrix.acme.example'),
          _token(
            workplaceFqdn: 'bob.twake.example',
            email: 'bob@acme.example',
            subject: 'bob',
          ),
        ),
        isTrue,
      );
    });

    test('no homeserver for an email that is not an address', () {
      final token = _token(workplaceFqdn: 'bob.twake.example', email: 'bob');

      expect(
        policy.takes(Uri.parse('https://matrix.twake.example'), token),
        isFalse,
      );
    });

    test('no homeserver for an address with two @', () {
      final token = _token(email: 'bob@other.example@acme.example');

      for (final homeserver in [
        'https://matrix.acme.example',
        'https://matrix.other.example',
      ]) {
        expect(policy.takes(Uri.parse(homeserver), token), isFalse);
      }
    });

    test('no homeserver when the addresses of the token name two domains', () {
      final token = _token(
        workplaceFqdn: 'bob.twake.example',
        email: 'bob@acme.example',
        subject: 'bob@other.example',
      );

      for (final homeserver in [
        'https://matrix.acme.example',
        'https://matrix.other.example',
        'https://matrix.twake.example',
      ]) {
        expect(policy.takes(Uri.parse(homeserver), token), isFalse);
      }
    });

    test('whatever the case of the host, with its default port', () {
      expect(
        policy.takes(Uri.parse('https://MATRIX.twake.EXAMPLE:443/'), alice),
        isTrue,
      );
    });

    for (final homeserver in [
      'https://matrix.other.example',
      'https://matrix.twake.example.other.example',
      'https://matrix.alice.twake.example',
      'https://matrix-twake.example',
      'https://twake.example',
      'https://chat.twake.example',
      'https://matrix.twake.example:8448',
      'https://user@matrix.twake.example',
      'http://matrix.twake.example',
      'https://matrix.twake.example.',
    ]) {
      test('not $homeserver', () {
        expect(policy.takes(Uri.parse(homeserver), alice), isFalse);
      });
    }

    test('not a homeserver of a domain the token does not name', () {
      expect(policy.takes(null, alice), isFalse);
      expect(
        policy.takes(
          Uri.parse('https://matrix.twake.example'),
          _token(subject: 'alice', email: 'alice@other.example'),
        ),
        isFalse,
      );
    });

    test('not a top-level domain', () {
      expect(
        policy.takes(
          Uri.parse('https://matrix.example'),
          _token(workplaceFqdn: 'alice.example', email: 'alice@example'),
        ),
        isFalse,
      );
    });
  });

  group('SsoHomeserverPolicy.mayTake', () {
    test('a homeserver at matrix.<domain>', () {
      expect(policy.mayTake(Uri.parse('https://matrix.acme.example')), isTrue);
    });

    for (final homeserver in [
      'https://chat.acme.example',
      'https://matrix.example',
      'https://matrix.acme.example:8448',
      'http://matrix.acme.example',
    ]) {
      test('not $homeserver', () {
        expect(policy.mayTake(Uri.parse(homeserver)), isFalse);
      });
    }
  });
}
