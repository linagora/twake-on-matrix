import 'dart:async';

import 'package:twake_chat/domain/contact/entities/personal_contact.dart';
import 'package:twake_chat/domain/contact/exceptions/personal_contact_exception.dart';
import 'package:twake_chat/domain/contact/repositories/personal_contact_repository.dart';

class FakePersonalContactRepository implements PersonalContactRepository {
  FakePersonalContactRepository([this.contact]);

  PersonalContact? contact;
  final renames = <String>[];
  bool fails = false;
  bool lookupFails = false;
  Object? unexpectedRenameError;
  Completer<void>? gate;

  @override
  Future<PersonalContact?> findByMatrixId(String matrixId) async {
    if (lookupFails) throw Exception('offline');
    return contact?.matrixId == matrixId ? contact : null;
  }

  @override
  Future<void> rename(PersonalContact contact, String name) async {
    renames.add(name);
    await gate?.future;
    if (unexpectedRenameError case final error?) throw error;
    if (fails) throw ContactRenameException(Exception('offline'));
    this.contact = contact.copyWith(displayName: name);
  }
}

const bobContact = PersonalContact(
  id: 'entry-1',
  matrixId: '@bob:server',
  displayName: 'Bob Old',
);
