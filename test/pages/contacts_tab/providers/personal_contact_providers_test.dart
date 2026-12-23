import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/data/contact/repositories/personal_contact_repository_impl.provider.dart';
import 'package:twake_chat/data/network/dio_client.dart';
import 'package:twake_chat/data/network/dio_client.provider.dart';
import 'package:twake_chat/pages/contacts_tab/providers/contacts_providers.dart';
import 'package:twake_chat/pages/contacts_tab/providers/personal_contact_providers.dart';
import 'package:twake_chat/pages/contacts_tab/providers/unified_contact_read_providers.dart';

import '../../../domain/contact/fakes/fake_personal_contact_repository.dart';

class _WronglyShapedServer implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{"contacts": [{"mxid": 42}]}',
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  const bob = '@bob:server';
  late FakePersonalContactRepository repository;

  setUp(() => repository = FakePersonalContactRepository(bobContact));

  ProviderContainer containerWith({String? currentUserId = '@me:server'}) =>
      ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          currentUserIdProvider.overrideWithValue(currentUserId),
          unifiedContactProvider(bob).overrideWithValue(null),
          personalContactRepositoryProvider.overrideWithValue(repository),
        ],
      );

  test('loads the saved entry of a person', () async {
    final container = containerWith();

    final contact = await container.read(personalContactProvider(bob).future);

    expect(contact, bobContact);
  });

  test('reads a failed lookup as no saved entry', () async {
    repository.lookupFails = true;
    final container = containerWith();

    final contact = await container.read(personalContactProvider(bob).future);

    expect(contact, isNull);
  });

  test(
    'a lookup that cannot be set up is an error, not a missing entry',
    () async {
      final container = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          currentUserIdProvider.overrideWithValue('@me:server'),
          unifiedContactProvider(bob).overrideWithValue(null),
          personalContactRepositoryProvider.overrideWith(
            (_) => throw StateError('not wired'),
          ),
        ],
      );

      await expectLater(
        container.read(personalContactProvider(bob).future),
        throwsA(isA<ProviderException>()),
      );
    },
  );

  test('has no saved entry without an account', () async {
    final container = containerWith(currentUserId: null);

    final contact = await container.read(personalContactProvider(bob).future);

    expect(contact, isNull);
  });

  test('has no saved entry for the own account', () async {
    final container = containerWith(currentUserId: bob);

    final contact = await container.read(personalContactProvider(bob).future);

    expect(contact, isNull);
  });

  test('reads a wrongly shaped lookup response as no saved entry', () async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        currentUserIdProvider.overrideWithValue('@me:server'),
        unifiedContactProvider(bob).overrideWithValue(null),
        tomDioClientProvider.overrideWithValue(
          DioClient(
            Dio(BaseOptions(baseUrl: 'https://tom.example'))
              ..httpClientAdapter = _WronglyShapedServer(),
          ),
        ),
      ],
    );

    final contact = await container.read(personalContactProvider(bob).future);

    expect(contact, isNull);
  });
}
