import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/direct_chat/exceptions/find_direct_chat_exception.dart';
import 'package:twake_chat/domain/group_info/exceptions/group_info_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/localized_exception_extension.dart';

Future<String> _localize(WidgetTester tester, Object error) async {
  late String text;
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: Builder(
        builder: (context) {
          text = error.toLocalizedString(context);
          return const SizedBox();
        },
      ),
    ),
  );
  return text;
}

MatrixException _serverError(int status, String errcode, String message) =>
    MatrixException(
      http.Response('{"errcode":"$errcode","error":"$message"}', status),
    );

const _noConnection = 'No connection to the server';
const _serverDown = 'The server is not responding. Try again later.';
const _generic = 'Oops, something went wrong…';

void _expectLocalized(String description, Object error, String expected) {
  testWidgets(description, (tester) async {
    expect(await _localize(tester, error), expected);
  });
}

void _connectionErrors() {
  group('connection errors', () {
    _expectLocalized(
      'a refused HTTP connection reads as no connection',
      http.ClientException(
        'SocketException: Connection refused (OS Error: Connection refused, '
        'errno = 61), address = localhost, port = 52310',
        Uri.parse('http://localhost:8008/_matrix/client/v3/rooms'),
      ),
      _noConnection,
    );
    _expectLocalized(
      'a socket error reads as no connection',
      const SocketException('reset'),
      _noConnection,
    );
    _expectLocalized(
      'a timeout reads as no connection',
      TimeoutException('slow'),
      _noConnection,
    );
    _expectLocalized(
      'a failed sync reads as no connection',
      SyncConnectionException(const SocketException('down')),
      _noConnection,
    );
    _expectLocalized(
      'an invite back that cannot be sent reads as no connection',
      const InviteBackFailedException('offline'),
      _noConnection,
    );
  });
}

void _serverErrors() {
  group('server errors', () {
    _expectLocalized(
      'an error page without a Matrix body asks to try again',
      Exception('http error response'),
      _serverDown,
    );
  });
}

void _matrixErrors() {
  group('Matrix errors', () {
    _expectLocalized(
      'an unknown Matrix error hides the raw server text',
      _serverError(400, 'M_UNKNOWN', 'Internal state mismatch for room'),
      _generic,
    );
    testWidgets('an unknown Matrix error logs its errcode only', (
      tester,
    ) async {
      Logs().outputEvents.clear();
      await _localize(
        tester,
        _serverError(400, 'M_UNKNOWN', 'Cannot invite @bob:example.com'),
      );

      final logged = Logs().outputEvents.map(
        (event) => '${event.title} ${event.exception ?? ''}',
      );
      expect(logged, contains(contains('M_UNKNOWN')));
      expect(logged, everyElement(isNot(contains('@bob:example.com'))));
    });
    _expectLocalized(
      'a file over the server limit keeps its own text',
      FileTooBigMatrixException(200, 100),
      'This file is too large to be sent.',
    );
    _expectLocalized(
      'a server-side size refusal says the file is too big',
      _serverError(413, 'M_TOO_LARGE', 'Upload request body is too large'),
      'This file is too large to be sent.',
    );
    _expectLocalized(
      'a deactivated account says so',
      _serverError(
        403,
        'M_USER_DEACTIVATED',
        'This account has been deactivated',
      ),
      'This account has been deactivated.',
    );
    _expectLocalized(
      'an invalid username says so',
      _serverError(400, 'M_INVALID_USERNAME', 'User ID can only contain...'),
      'Invalid username',
    );
    _expectLocalized(
      'a forbidden error keeps its own text',
      _serverError(403, 'M_FORBIDDEN', 'Nope'),
      'No permission',
    );
  });
}

void _groupInfoErrors() {
  group('group info errors', () {
    final forbidden = _serverError(403, 'M_FORBIDDEN', 'Nope');
    _expectLocalized(
      'a refused encryption shows its cause',
      EnableGroupEncryptionException(forbidden),
      'No permission',
    );
    _expectLocalized(
      'scheduled messages ask to be cancelled first',
      const PendingScheduledMessagesException(),
      'Messages are scheduled in this chat and would be sent unencrypted. '
          'Cancel them before enabling encryption.',
    );
    _expectLocalized(
      'a refused save shows its cause',
      SaveGroupInfoException(forbidden),
      'No permission',
    );
    _expectLocalized(
      'a blank group name asks for a name',
      const InvalidGroupNameException('  '),
      'This field cannot be blank',
    );
  });
}

void main() {
  group('toLocalizedString', () {
    _connectionErrors();
    _serverErrors();
    _matrixErrors();
    _groupInfoErrors();
  });
}
