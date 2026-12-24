import 'package:twake_chat/data/model/addressbook/address_book.dart';

abstract class PersonalContactDatasource {
  Future<List<AddressBook>> fetchPersonalContacts();

  Future<void> updateDisplayName({
    required String id,
    required String matrixId,
    required String displayName,
  });
}
