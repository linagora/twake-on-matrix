import 'package:flutter_riverpod/misc.dart' show Override, ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/presence/datasources/own_status_datasource.dart';
import 'package:twake_chat/data/presence/datasources_impl/matrix_own_presence_source.provider.dart';
import 'package:twake_chat/data/presence/datasources_impl/status_preset_store.dart';
import 'package:twake_chat/data/presence/repositories/own_status_repository_impl.provider.dart';
import 'package:twake_chat/domain/account/exceptions/account_exception.dart';
import 'package:twake_chat/domain/presence/entities/status_preset.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

class _Account extends Fake implements Client {
  _Account(this.userID);

  @override
  final String userID;
}

class _Accounts extends AccountClients {
  _Accounts(this.clients);

  final List<Client> clients;

  @override
  List<Client> build() => clients;
}

class _KeptPresets extends StatusPresetStore {
  const _KeptPresets();

  @override
  Future<StatusPreset> read(_) async => StatusPreset.onHoliday;
}

class _MutedSource extends Fake implements OwnStatusDatasource {
  @override
  bool get isDoNotDisturbOn => true;
}

void main() {
  const me = '@me:server';
  final account = _Account(me);

  ProviderContainer container([List<Override> overrides = const []]) =>
      ProviderContainer.test(
        retry: (_, _) => null,
        overrides: [
          accountClientsProvider.overrideWith(() => _Accounts([account])),
          statusPresetStoreProvider.overrideWithValue(const _KeptPresets()),
          ...overrides,
        ],
      );

  test('reads the preset from the store the app provides', () async {
    final repository = container().read(ownStatusRepositoryProvider(me));

    expect(await repository.readPreset(), StatusPreset.onHoliday);
  });

  test('reads the rule through the own status source of the client', () {
    final repository = container([
      ownStatusDatasourceProvider(account).overrideWithValue(_MutedSource()),
    ]).read(ownStatusRepositoryProvider(me));

    expect(repository.isDoNotDisturbOn, isTrue);
  });

  test('shares one own presence source with the Do not disturb publisher, '
      'also while nobody listens', () async {
    final shared = container();
    final source = shared.read(ownStatusDatasourceProvider(account));
    await pumpEventQueue();

    expect(
      shared.read(doNotDisturbPublishSourceProvider(account)),
      same(source),
    );
  });

  test('an account without a client has no repository', () {
    expect(
      () => container().read(ownStatusRepositoryProvider('@gone:server')),
      throwsA(
        isA<ProviderException>().having(
          (e) => e.exception,
          'exception',
          isA<NoActiveClientException>(),
        ),
      ),
    );
  });
}
