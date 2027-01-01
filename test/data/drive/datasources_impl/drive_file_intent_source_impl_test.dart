import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_file_intent_source.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_file_intent_source_impl.dart';
import 'package:twake_chat/data/drive/sources/workplace_token_exchange.dart';
import 'package:twake_chat/data/drive/sources/workplace_token_exchange.provider.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_intent_source.dart';

import '../../../domain/drive/support/fake_drive_save.dart';
import '../support/fake_http_adapter.dart';

Map<String, Object?> _intentAnswer(
  String action, {
  List<String> services = const ['https://drive.example/#/intents/1'],
}) => {
  'data': {
    'id': 'intent-1',
    'type': 'io.cozy.intents',
    'attributes': {
      'action': action,
      'type': 'io.cozy.files',
      'permissions': ['GET'],
      'services': [
        for (final href in services) {'href': href},
      ],
      'client': 'https://chat.example',
    },
  },
};

void main() {
  late FakeHttpAdapter adapter;
  late ResponseBody Function(RequestOptions) onExchange;
  late ResponseBody Function(RequestOptions) onIntents;
  late Future<DriveSession> Function() renew;

  setUp(() {
    renew = () async => driveSession('second');
    onExchange = (_) => jsonResponse({'access_token': 'drive-token'});
    onIntents = (_) => jsonResponse(_intentAnswer('UPLOAD'));
    adapter = FakeHttpAdapter(
      (options) => options.path.endsWith('/auth/token_exchange')
          ? onExchange(options)
          : onIntents(options),
    );
  });

  WorkplaceTokenExchange exchange() => WorkplaceTokenExchangeImpl(
    dio: Dio()..httpClientAdapter = adapter,
    requireHttps: true,
  );

  Future<DriveIntent> create([
    DriveFileIntentAction action = DriveFileIntentAction.upload,
  ]) => DriveFileIntentSourceImpl(exchange()).createFileIntent(
    action,
    session: driveSession('first'),
    renewSession: () => renew(),
  );

  for (final (action, name) in [
    (DriveFileIntentAction.upload, 'UPLOAD'),
    (DriveFileIntentAction.move, 'MOVE'),
  ]) {
    test('creates the $name intent with the Drive token', () async {
      onIntents = (_) => jsonResponse(_intentAnswer(name));

      final intent = await create(action);

      expect(
        intent,
        DriveIntent(
          intentId: 'intent-1',
          intentUrl: Uri.parse('https://drive.example/#/intents/1'),
          client: 'https://chat.example',
        ),
      );
      final request = adapter.requests.last;
      expect(request.uri.origin, 'https://alice.twake.example');
      expect(request.uri.path, '/intents');
      expect(request.headers['Authorization'], 'Bearer drive-token');
      final attributes =
          ((request.data as Map)['data'] as Map)['attributes'] as Map;
      expect(attributes['action'], name);
      expect(attributes['type'], 'io.cozy.files');
    });
  }

  test('renews a stale token once and retries with the new one', () async {
    var renewals = 0;
    renew = () async {
      renewals++;
      return driveSession('second');
    };
    onExchange = (options) => (options.data as Map)['id_token'] == 'first'
        ? jsonResponse({'error': 'stale'}, 401)
        : jsonResponse({'access_token': 'drive-token'});

    expect((await create()).intentId, 'intent-1');
    expect(renewals, 1);
    expect(
      adapter.requests.where(
        (request) => request.path.endsWith('/auth/token_exchange'),
      ),
      hasLength(2),
    );
  });

  test('a renewal the user cancelled stays a cancel', () async {
    onExchange = (_) => jsonResponse({'error': 'stale'}, 401);
    renew = () async => throw const DriveRunCancelled();

    await expectLater(create(), throwsA(isA<DriveRunCancelled>()));
  });

  test('an answer without a service is a missing service', () async {
    onIntents = (_) => jsonResponse(_intentAnswer('UPLOAD', services: []));

    await expectLater(create(), throwsA(isA<DriveServiceMissing>()));
  });

  for (final (name, answer) in [
    ('401', () => jsonResponse({}, 401)),
    ('413', () => jsonResponse({}, 413)),
    ('429', () => jsonResponse({}, 429)),
    ('500', () => jsonResponse({}, 500)),
    ('broken JSON', () => ResponseBody.fromString('{"data":', 200)),
    ('an empty body', () => ResponseBody.fromString('', 200)),
    (
      'no connection',
      () => throw DioException.connectionError(
        requestOptions: RequestOptions(),
        reason: 'offline',
      ),
    ),
    (
      'no answer in time',
      () => throw DioException.receiveTimeout(
        timeout: const Duration(seconds: 120),
        requestOptions: RequestOptions(),
      ),
    ),
    (
      'an http link',
      () => jsonResponse(
        _intentAnswer('UPLOAD', services: ['http://drive.example/1']),
      ),
    ),
  ]) {
    test('$name from the intent call is a failed intent', () async {
      onIntents = (_) => answer();

      await expectLater(create(), throwsA(isA<DriveIntentFailed>()));
    });
  }

  for (final status in [400, 429, 500]) {
    test('$status from the token exchange is a failed intent', () async {
      onExchange = (_) => jsonResponse({}, status);

      await expectLater(create(), throwsA(isA<DriveIntentFailed>()));
    });
  }

  test(
    'the provider creates the intent through the Drive token exchange',
    () async {
      final container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          workplaceTokenExchangeProvider.overrideWithValue(exchange()),
        ],
      );

      final intent = await container
          .read(driveFileIntentSourceProvider)
          .createFileIntent(
            DriveFileIntentAction.upload,
            session: driveSession('first'),
            renewSession: () => renew(),
          );

      expect(intent.intentId, 'intent-1');
    },
  );
}
