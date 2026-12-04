import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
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

void main() {
  const noConnection = 'No connection to the server';
  const serverDown = 'The server is not responding. Try again later.';
  const generic = 'Oops, something went wrong…';

  group('toLocalizedString', () {
    testWidgets('a refused HTTP connection reads as no connection', (
      tester,
    ) async {
      final error = http.ClientException(
        'SocketException: Connection refused (OS Error: Connection refused, '
        'errno = 61), address = localhost, port = 52310',
        Uri.parse('http://localhost:8008/_matrix/client/v3/rooms'),
      );

      expect(await _localize(tester, error), noConnection);
    });

    testWidgets('a socket error reads as no connection', (tester) async {
      expect(
        await _localize(tester, const SocketException('reset')),
        noConnection,
      );
    });

    testWidgets('a timeout reads as no connection', (tester) async {
      expect(await _localize(tester, TimeoutException('slow')), noConnection);
    });

    testWidgets('a failed sync reads as no connection', (tester) async {
      expect(
        await _localize(
          tester,
          SyncConnectionException(const SocketException('down')),
        ),
        noConnection,
      );
    });

    testWidgets('a 5xx server error asks to try again', (tester) async {
      expect(
        await _localize(tester, _serverError(502, 'M_UNKNOWN', 'Bad gateway')),
        serverDown,
      );
    });

    testWidgets('an error page without a Matrix body asks to try again', (
      tester,
    ) async {
      expect(
        await _localize(tester, Exception('http error response')),
        serverDown,
      );
    });

    testWidgets('an unknown Matrix error hides the raw server text', (
      tester,
    ) async {
      final text = await _localize(
        tester,
        _serverError(400, 'M_UNKNOWN', 'Internal state mismatch for room'),
      );

      expect(text, generic);
    });

    testWidgets('a file over the server limit keeps its own text', (
      tester,
    ) async {
      expect(
        await _localize(tester, FileTooBigMatrixException(200, 100)),
        'The server reports that the file is too large to be sent.',
      );
    });

    testWidgets('a forbidden error keeps its own text', (tester) async {
      expect(
        await _localize(tester, _serverError(403, 'M_FORBIDDEN', 'Nope')),
        'No permission',
      );
    });
  });
}
