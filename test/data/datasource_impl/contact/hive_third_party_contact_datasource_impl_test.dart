import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:twake_chat/data/datasource_impl/contact/hive_third_party_contact_datasource_impl.dart';
import 'package:twake_chat/data/hive/hive_collection_tom_database.dart';
import 'package:twake_chat/di/global/get_it_initializer.dart';
import 'package:twake_chat/domain/model/contact/contact.dart';

class _Box extends Fake implements CollectionBox<Map> {
  final _values = <String, Map>{};

  @override
  Future<List<String>> getAllKeys() async => _values.keys.toList();

  @override
  Future<List<Map?>> getAll(List<String> keys) async =>
      keys.map((key) => _values[key]).toList();

  @override
  Future<void> put(String key, Map val, [Object? transaction]) async =>
      _values[key] = val;
}

class _Database extends Fake implements HiveCollectionToMDatabase {
  @override
  final CollectionBox<Map> thirdPartyContactsBox = _Box();
}

void main() {
  setUp(
    () => getIt.registerSingletonAsync<HiveCollectionToMDatabase>(
      () async => _Database(),
    ),
  );
  tearDown(GetIt.I.reset);

  test('an account reads its own contacts, not those of an account whose id '
      'starts the same', () async {
    final datasource = HiveThirdPartyContactDatasourceImpl();
    await datasource.saveThirdPartyContactsForUser('@a:s', [
      const Contact(id: 'mine'),
    ]);
    await datasource.saveThirdPartyContactsForUser('@a:s.org', [
      const Contact(id: 'other'),
    ]);

    final contacts = await datasource.getThirdPartyContactByUserId('@a:s');

    expect(contacts.map((contact) => contact.id), ['mine']);
  });
}
