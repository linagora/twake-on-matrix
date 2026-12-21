import 'dart:async';

import 'package:dio/dio.dart';
import 'package:twake_chat/data/contact/datasources/personal_contact_datasource.dart';
import 'package:twake_chat/data/model/addressbook/address_book.dart';
import 'package:twake_chat/data/network/dio_client.dart';
import 'package:twake_chat/data/network/tom_endpoint.dart';

class PersonalContactDatasourceImpl implements PersonalContactDatasource {
  const PersonalContactDatasourceImpl(this._client);

  static const _requestTimeout = Duration(seconds: 30);

  static const _unexpectedShape = FormatException('Unexpected address book');

  final DioClient _client;

  @override
  Future<List<AddressBook>> fetchPersonalContacts() async {
    final cancelToken = CancelToken();
    final Object? body = await _client
        .get(
          TomEndpoint.addressbookServicePath.path,
          queryParameters: const {'personal': 'true'},
          cancelToken: cancelToken,
        )
        .timeout(_requestTimeout, onTimeout: () => _cancel(cancelToken));
    if (body is! Map<String, dynamic>) throw _unexpectedShape;
    final contacts = body['contacts'] ?? const [];
    if (contacts is! List<dynamic>) throw _unexpectedShape;
    return contacts.map(_addressBookFrom).toList();
  }

  @override
  Future<void> updateDisplayName({
    required String id,
    required String matrixId,
    required String displayName,
  }) async {
    final cancelToken = CancelToken();
    await _client
        .put(
          '${TomEndpoint.addressbookServicePath.path}/${Uri.encodeComponent(id)}',
          data: {'mxid': matrixId, 'display_name': displayName},
          cancelToken: cancelToken,
        )
        .timeout(_requestTimeout, onTimeout: () => _cancel(cancelToken));
  }

  Never _cancel(CancelToken cancelToken) {
    cancelToken.cancel();
    throw TimeoutException(null, _requestTimeout);
  }

  AddressBook _addressBookFrom(Object? entry) {
    if (entry is! Map<String, dynamic>) throw _unexpectedShape;
    String? text(String key) => switch (entry[key]) {
      final String? value => value,
      _ => throw _unexpectedShape,
    };
    return AddressBook(
      id: text('id'),
      addressbookId: text('addressbook_id'),
      mxid: text('mxid'),
      displayName: text('display_name'),
    );
  }
}
