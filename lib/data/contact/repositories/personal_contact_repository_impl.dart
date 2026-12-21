import 'dart:async';

import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/data/contact/datasources/personal_contact_datasource.dart';
import 'package:twake_chat/domain/contact/entities/personal_contact.dart';
import 'package:twake_chat/domain/contact/exceptions/personal_contact_exception.dart';
import 'package:twake_chat/domain/contact/repositories/personal_contact_repository.dart';

class PersonalContactRepositoryImpl implements PersonalContactRepository {
  const PersonalContactRepositoryImpl(this._datasource);

  final PersonalContactDatasource _datasource;

  @override
  Future<PersonalContact?> findByMatrixId(String matrixId) async {
    final contacts = await _datasource.fetchPersonalContacts();
    final entry = contacts.firstWhereOrNull(
      (contact) =>
          contact.mxid == matrixId &&
          contact.id != null &&
          contact.addressbookId != null,
    );
    if (entry == null) return null;
    return PersonalContact(
      id: entry.id!,
      matrixId: matrixId,
      displayName: entry.displayName ?? '',
    );
  }

  @override
  Future<void> rename(PersonalContact contact, String name) async {
    try {
      await _datasource.updateDisplayName(
        id: contact.id,
        matrixId: contact.matrixId,
        displayName: name,
      );
    } on Exception catch (exception, stackTrace) {
      if (exception is DioException || exception is TimeoutException) {
        Logs().w('PersonalContactRepository::rename', exception, stackTrace);
      } else {
        Logs().e('PersonalContactRepository::rename', exception, stackTrace);
      }
      throw ContactRenameException(exception);
    }
  }
}
