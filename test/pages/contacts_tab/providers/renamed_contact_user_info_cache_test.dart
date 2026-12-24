import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/contact/phonebook/address_book_broadcaster.dart';
import 'package:twake_chat/data/contact/phonebook/renamed_contact_publisher.dart';
import 'package:twake_chat/data/contact/sources/tom_user_info_source.dart';
import 'package:twake_chat/data/network/dio_cache_option.dart';
import 'package:twake_chat/data/network/dio_client.dart';
import 'package:twake_chat/data/network/dio_client.provider.dart';
import 'package:twake_chat/data/network/interceptor/authorization_interceptor.dart';
import 'package:twake_chat/data/network/interceptor/matrix_dio_cache_interceptor.dart';
import 'package:twake_chat/data/network/interceptor/matrix_dio_cache_interceptor.provider.dart';
import 'package:twake_chat/data/repository/user_info_repository.provider.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/app_state/user_info/get_user_info_state.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_kind.dart';
import 'package:twake_chat/domain/contact/entities/contact_source_value.dart';
import 'package:twake_chat/domain/contact/entities/unified_contact.dart';
import 'package:twake_chat/domain/contact/sources/contact_source.dart';
import 'package:twake_chat/domain/contact/sources/phonebook_resolver.dart';
import 'package:twake_chat/domain/repository/user_info/user_info_repository.dart';
import 'package:twake_chat/domain/usecase/user_info/get_user_info_interactor.dart';
import 'package:twake_chat/pages/contacts_tab/providers/contacts_providers.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';

import '../../../domain/contact/fakes/fake_unified_contact_repository.dart';

const _alice = '@alice:server';
const _dave = '@dave:server';
const _bob = '@bob:server';
const _carol = '@carol:server';

class _NoPhonebook extends Fake implements PhonebookResolver {}

class _TomServer implements HttpClientAdapter {
  final names = <(String, String), String>{};
  final requests = <String>[];
  bool offline = false;
  Completer<void>? gate;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final authorization =
        options.headers[HttpHeaders.authorizationHeader] as String;
    final viewer = authorization.split(' ')[1];
    final matrixId = Uri.decodeComponent(options.uri.pathSegments.last);
    requests.add(matrixId);
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    final body = jsonEncode({
      'uid': matrixId,
      'display_name': names[(viewer, matrixId)],
      'avatar': 'mxc://$matrixId',
    });
    await gate?.future;
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _AddressBook implements ContactSource {
  _AddressBook(this._server);

  final _TomServer _server;

  @override
  ContactSourceKind get kind => ContactSourceKind.tomAddressBook;

  @override
  Future<List<SourcedContact>> fetch(String userId) async => [
    for (final MapEntry(key: (viewer, matrixId), value: name)
        in _server.names.entries)
      if (viewer == userId)
        SourcedContact(
          matrixId: matrixId,
          value: ContactSourceValue(kind: kind, displayName: name),
        ),
  ];
}

class _App {
  final server = _TomServer();
  final authorization = AuthorizationInterceptor();
  final cache = MatrixDioCacheInterceptor(
    options: DioCacheOption().getMemCacheOptions(),
  );
  late final client = DioClient(
    Dio(BaseOptions(baseUrl: 'https://tom.example'))
      ..httpClientAdapter = server
      ..interceptors.addAll([authorization, cache]),
  );
}

class _Account {
  _Account(this.userId, this._app) {
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        activeUserIdProvider.overrideWithValue(userId),
        unifiedContactRepositoryProvider.overrideWithValue(_store),
        contactSourcesProvider.overrideWithValue([_AddressBook(_app.server)]),
        phonebookResolverProvider.overrideWithValue(_NoPhonebook()),
        tomUserInfoEnricherProvider.overrideWith(
          (ref) => TomUserInfoSource(
            repository: _store,
            userInfoRepository: ref.watch(userInfoRepositoryProvider),
            policy: ref.watch(contactResolutionPolicyProvider),
            activeUserId: () =>
                _app.authorization.accessToken?.split(' ').first,
            failureCooldown: Duration.zero,
          ),
        ),
        memCacheDioInterceptorProvider.overrideWithValue(_app.cache),
        tomDioClientProvider.overrideWithValue(_app.client),
      ],
    );
    addTearDown(_store.dispose);
  }

  final String userId;
  final _App _app;
  final _store = FakeUnifiedContactRepository();
  late final ProviderContainer container;

  Future<void> refresh() =>
      container.read(contactSyncServiceProvider(userId)).refresh();

  UnifiedContact? contact(String matrixId) => _store.store[matrixId];

  void activate({String session = ''}) =>
      _app.authorization.accessToken = '$userId $session';

  Future<void> rename(String matrixId, String name) => RenamedContactPublisher(
    container.read(contactSyncServiceProvider(userId)),
    AddressBookBroadcaster(() => null),
  ).publish(matrixId, name);

  void letADayPass() {
    final yesterday = DateTime.now().toUtc().subtract(
      const Duration(hours: 25),
    );
    _store.store.updateAll(
      (_, contact) => contact.copyWith(
        sources: [
          for (final source in contact.sources)
            source.copyWith(updatedAt: yesterday),
        ],
      ),
    );
  }

  Future<String?> profileName(String matrixId) async {
    if (!getIt.isRegistered<UserInfoRepository>()) {
      getIt.registerSingleton<UserInfoRepository>(
        container.read(userInfoRepositoryProvider),
      );
      addTearDown(() => getIt.unregister<UserInfoRepository>());
    }
    final last = await const GetUserInfoInteractor()
        .execute(userId: matrixId)
        .last;
    final success = last.getOrElse(() => throw StateError('$last'));
    return (success as GetUserInfoSuccess).userInfo.displayName;
  }
}

void main() {
  late _App app;
  late _TomServer server;
  late _Account alice;
  late _Account dave;

  setUp(() async {
    getIt.registerSingleton<MemCacheStore>(MemCacheStore());
    addTearDown(() => getIt.unregister<MemCacheStore>());
    app = _App();
    server = app.server
      ..names[(_alice, _bob)] = 'Bob Old'
      ..names[(_alice, _carol)] = 'Carol'
      ..names[(_dave, _bob)] = 'Bobby';
    dave = _Account(_dave, app);
    alice = _Account(_alice, app)..activate();
    await alice.refresh();
    server.requests.clear();
  });

  test('a rename made on another device brings the new name', () async {
    server.names[(_alice, _bob)] = 'Robert';

    await alice.refresh();

    expect(alice.contact(_bob)?.resolvedDisplayName, 'Robert');
    expect(alice.contact(_bob)?.avatarUrl, 'mxc://$_bob');
    expect(server.requests, [_bob]);
  });

  test('the renaming device still shows the new name a day later', () async {
    server.names[(_alice, _bob)] = 'Robert';
    await alice.rename(_bob, 'Robert');
    server.requests.clear();
    alice.letADayPass();

    await alice.refresh();

    expect(alice.contact(_bob)?.resolvedDisplayName, 'Robert');
    expect(server.requests, [_bob, _carol]);
  });

  test('a failed refetch keeps the new name and the avatar', () async {
    server
      ..names[(_alice, _bob)] = 'Robert'
      ..offline = true;

    await alice.refresh();

    expect(server.requests, [_bob]);
    expect(alice.contact(_bob)?.resolvedDisplayName, 'Robert');
    expect(alice.contact(_bob)?.avatarUrl, 'mxc://$_bob');
  });

  test('a failed refetch is retried by a later refresh', () async {
    server
      ..names[(_alice, _bob)] = 'Robert'
      ..offline = true;
    await alice.refresh();
    server
      ..offline = false
      ..requests.clear();

    await alice.refresh();
    await alice.refresh();

    expect(server.requests, [_bob]);
    expect(alice.contact(_bob)?.resolvedDisplayName, 'Robert');
  });

  test('the profile screen reads the new name after the refetch', () async {
    expect(await alice.profileName(_bob), 'Bob Old');
    server.names[(_alice, _bob)] = 'Robert';
    await alice.refresh();
    server.requests.clear();

    expect(await alice.profileName(_bob), 'Robert');
    expect(server.requests, isEmpty);
  });

  test('a name padded with spaces is not a rename', () async {
    server.names[(_alice, _bob)] = 'Bob Old ';

    await alice.refresh();

    expect(server.requests, isEmpty);
  });

  test('the renaming device shows the new name in a profile it had '
      'read', () async {
    expect(await alice.profileName(_bob), 'Bob Old');
    server.names[(_alice, _bob)] = 'Robert';

    await alice.rename(_bob, 'Robert');

    expect(await alice.profileName(_bob), 'Robert');
  });

  test('the renaming device shows the new name in a profile opened for the '
      'first time', () async {
    server.names[(_alice, _bob)] = 'Robert';

    await alice.rename(_bob, 'Robert');

    expect(await alice.profileName(_bob), 'Robert');
  });

  test('two accounts on one server each keep the name they gave', () async {
    dave.activate();
    await dave.refresh();
    expect(await dave.profileName(_bob), 'Bobby');

    alice
      ..activate()
      ..letADayPass();
    await alice.refresh();
    expect(await alice.profileName(_bob), 'Bob Old');

    dave.activate();
    expect(await dave.profileName(_bob), 'Bobby');
    expect(dave.contact(_bob)?.resolvedDisplayName, 'Bobby');
    expect(alice.contact(_bob)?.resolvedDisplayName, 'Bob Old');
  });

  test('an answer that arrives after a switch stays with the account that '
      'asked', () async {
    server
      ..names[(_alice, _bob)] = 'Robert'
      ..gate = Completer<void>();
    final refresh = alice.refresh();
    await pumpEventQueue();
    expect(server.requests, [_bob]);

    dave.activate();
    server.gate!.complete();
    await refresh;

    expect(await dave.profileName(_bob), 'Bobby');
    alice.activate();
    server.requests.clear();
    expect(await alice.profileName(_bob), 'Robert');
    expect(server.requests, isEmpty);
  });

  test('a renewed access token costs one more request', () async {
    alice.activate(session: 'renewed');

    await alice.profileName(_bob);
    await alice.profileName(_bob);

    expect(server.requests, [_bob]);
  });
}
