import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/contact/datasources_impl/personal_contact_datasource_impl.dart';
import 'package:twake_chat/data/contact/repositories/personal_contact_repository_impl.dart';
import 'package:twake_chat/data/network/dio_client.dart';
import 'package:twake_chat/domain/contact/entities/personal_contact.dart';
import 'package:twake_chat/domain/contact/exceptions/personal_contact_exception.dart';

class _Server implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int status = 200;
  List<Map<String, Object?>> contacts = const [];
  String? rawBody;
  Completer<void>? hold;
  bool cancelled = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    cancelFuture?.then((_) => cancelled = true);
    await hold?.future;
    return ResponseBody.fromString(
      rawBody ?? jsonEncode({'contacts': contacts}),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FailingClient extends DioClient {
  _FailingClient(this._failure) : super(Dio());

  final Exception _failure;

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) => Future.error(_failure);

  @override
  Future<dynamic> put(
    String path, {
    data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) => Future.error(_failure);
}

void main() {
  late _Server server;
  late PersonalContactRepositoryImpl repository;

  PersonalContactRepositoryImpl repositoryWith() {
    final dio = Dio(BaseOptions(baseUrl: 'https://tom.example'))
      ..httpClientAdapter = server;
    return PersonalContactRepositoryImpl(
      PersonalContactDatasourceImpl(DioClient(dio)),
    );
  }

  PersonalContactRepositoryImpl repositoryFailingWith(Exception failure) =>
      PersonalContactRepositoryImpl(
        PersonalContactDatasourceImpl(_FailingClient(failure)),
      );

  Iterable<LogEvent> logsAt(Level level) =>
      Logs().outputEvents.where((event) => event.level == level);

  setUp(() {
    server = _Server();
    repository = repositoryWith();
  });

  Matcher renameFailureCausedBy(Matcher cause) => throwsA(
    isA<ContactRenameException>().having(
      (exception) => exception.cause,
      'cause',
      cause,
    ),
  );

  const contact = PersonalContact(
    id: 'entry/1',
    matrixId: '@bob:server',
    displayName: 'Bob',
  );

  test('finds the personal entry of a Matrix ID', () async {
    server.contacts = [
      {
        'id': 'entry-1',
        'addressbook_id': 'book',
        'mxid': '@bob:server',
        'display_name': 'Bob',
      },
    ];

    final found = await repository.findByMatrixId('@bob:server');

    expect(found?.id, 'entry-1');
    expect(found?.displayName, 'Bob');
    expect(server.requests.single.uri.queryParameters, {'personal': 'true'});
  });

  test('ignores a directory result, which has no address book', () async {
    server.contacts = [
      {'id': 'ldap-1', 'mxid': '@bob:server', 'display_name': 'Bob'},
    ];

    expect(await repository.findByMatrixId('@bob:server'), isNull);
  });

  test('updates the existing entry instead of creating one', () async {
    await repository.rename(contact, 'Robert');

    final request = server.requests.single;
    expect(request.method, 'PUT');
    expect(request.path, '/_twake/addressbook/entry%2F1');
    expect(request.data, {'mxid': '@bob:server', 'display_name': 'Robert'});
  });

  test('turns a server error into a typed exception with its cause', () async {
    server.status = 500;

    await expectLater(
      repository.rename(contact, 'Robert'),
      renameFailureCausedBy(isA<DioException>()),
    );
  });

  test('turns a rate limit into a typed exception', () async {
    server.status = 429;

    await expectLater(
      repository.rename(contact, 'Robert'),
      renameFailureCausedBy(
        isA<DioException>().having(
          (exception) => exception.response?.statusCode,
          'status',
          429,
        ),
      ),
    );
  });

  test('turns a rename timeout into a typed exception', () async {
    await expectLater(
      repositoryFailingWith(
        TimeoutException('no answer'),
      ).rename(contact, 'Robert'),
      renameFailureCausedBy(isA<TimeoutException>()),
    );
  });

  for (final (name, failure) in [
    ('a server error', DioException(requestOptions: RequestOptions())),
    ('a timeout', TimeoutException('no answer')),
  ]) {
    test('logs $name of a rename as a warning, not an error', () async {
      Logs().outputEvents.clear();

      await expectLater(
        repositoryFailingWith(failure).rename(contact, 'Robert'),
        throwsA(isA<ContactRenameException>()),
      );

      expect(logsAt(Level.error), isEmpty);
      expect(logsAt(Level.warning), hasLength(1));
    });
  }

  test('gives up and cancels a rename the server never answers', () {
    fakeAsync((async) {
      server.hold = Completer<void>();
      Object? failure;
      repository
          .rename(contact, 'Robert')
          .then<void>((_) {}, onError: (Object error) => failure = error);

      async.elapse(const Duration(seconds: 31));

      expect(
        failure,
        isA<ContactRenameException>().having(
          (exception) => exception.cause,
          'cause',
          isA<TimeoutException>(),
        ),
      );
      expect(server.cancelled, isTrue);
    });
  });

  test('gives up and cancels a lookup the server never answers', () {
    fakeAsync((async) {
      server.hold = Completer<void>();
      Object? failure;
      repository
          .findByMatrixId('@bob:server')
          .then<void>((_) {}, onError: (Object error) => failure = error);

      async.elapse(const Duration(seconds: 31));

      expect(failure, isA<TimeoutException>());
      expect(server.cancelled, isTrue);
    });
  });

  test('a lookup timeout fails as an Exception and warns once', () async {
    Logs().outputEvents.clear();
    await expectLater(
      repositoryFailingWith(
        TimeoutException('no answer'),
      ).findByMatrixId('@bob:server'),
      throwsA(isA<TimeoutException>()),
    );
    expect(logsAt(Level.warning), hasLength(1));
  });

  for (final body in [
    '[]',
    '{"contacts": "bob"}',
    '{"contacts": [{"mxid": 42}]}',
    '{"contacts": ["bob"]}',
  ]) {
    test(
      'a wrongly shaped lookup response $body fails as an Exception',
      () async {
        server.rawBody = body;

        await expectLater(
          repository.findByMatrixId('@bob:server'),
          throwsA(isA<FormatException>()),
        );
      },
    );
  }

  test('turns a malformed rename response into a typed exception', () async {
    server.rawBody = '{not json';

    await expectLater(
      repository.rename(contact, 'Robert'),
      throwsA(isA<ContactRenameException>()),
    );
  });

  test('a malformed lookup response fails as an Exception', () async {
    server.rawBody = '{not json';

    await expectLater(
      repository.findByMatrixId('@bob:server'),
      throwsA(isA<Exception>()),
    );
  });
}
