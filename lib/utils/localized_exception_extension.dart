import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'package:twake_chat/domain/direct_chat/exceptions/find_direct_chat_exception.dart';
import 'package:twake_chat/domain/group_info/exceptions/group_info_exception.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:matrix/matrix.dart';

import 'uia_request_manager.dart';

extension LocalizedExceptionExtension on Object {
  String toLocalizedString(BuildContext context) {
    final l10n = L10n.of(context)!;
    final self = this;
    if (self is GroupInfoException) {
      return _groupInfoMessage(self, context);
    }
    if (self is FileTooBigMatrixException) {
      return l10n.fileIsTooBigForServer;
    }
    if (self is MatrixException) {
      switch (self.error) {
        case MatrixError.M_FORBIDDEN:
          return l10n.noPermission;
        case MatrixError.M_LIMIT_EXCEEDED:
          return l10n.tooManyRequestsWarning;
        case MatrixError.M_TOO_LARGE:
          return l10n.fileIsTooBigForServer;
        case MatrixError.M_USER_DEACTIVATED:
          return l10n.accountDeactivated;
        case MatrixError.M_INVALID_USERNAME:
          return l10n.invalidUsername;
        default:
          Logs().w('Unhandled server error: ${self.errcode}');
          return l10n.oopsSomethingWentWrong;
      }
    }
    if (this is BadServerLoginTypesException) {
      final serverVersions = (this as BadServerLoginTypesException)
          .serverLoginTypes
          .toString()
          .replaceAll('{', '"')
          .replaceAll('}', '"');
      final supportedVersions = (this as BadServerLoginTypesException)
          .supportedLoginTypes
          .toString()
          .replaceAll('{', '"')
          .replaceAll('}', '"');
      return l10n.badServerLoginTypesException(
        serverVersions,
        supportedVersions,
        supportedVersions,
      );
    }
    if (self is SocketException ||
        self is http.ClientException ||
        self is TimeoutException ||
        self is SyncConnectionException ||
        self is InviteBackFailedException) {
      return l10n.noConnectionToTheServer;
    }
    // The SDK throws this for an error response without a Matrix body,
    // such as a proxy's 502 page.
    if (self is Exception &&
        self.toString() == 'Exception: http error response') {
      return l10n.serverNotResponding;
    }
    if (this is String) return toString();
    if (this is UiaException) return toString();
    Logs().w('Something went wrong: ', this);
    return l10n.oopsSomethingWentWrong;
  }
}

String _groupInfoMessage(GroupInfoException error, BuildContext context) =>
    switch (error) {
      InvalidGroupNameException() => L10n.of(context)!.thisFieldCannotBeBlank,
      PendingScheduledMessagesException() => L10n.of(
        context,
      )!.encryptionBlockedByScheduledMessages,
      SaveGroupInfoException() || EnableGroupEncryptionException() =>
        error.cause.toLocalizedString(context),
    };
