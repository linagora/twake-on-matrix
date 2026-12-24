import 'package:dio/dio.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:twake_chat/data/drive/sources/workplace_token_exchange.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_intent_source.dart';
import 'package:twake_drive_picker/core.dart';

class DriveFileIntentSourceImpl implements DriveFileIntentSource {
  const DriveFileIntentSourceImpl(this._exchange);

  final WorkplaceTokenExchange _exchange;

  @override
  Future<DriveIntent> createFileIntent(
    DriveFileIntentAction action, {
    required DriveSession session,
    required Future<DriveSession> Function() renewSession,
  }) async {
    try {
      final intent = await _exchange.run(
        session: session,
        renewSession: renewSession,
        callOf: (_, repository) => CreateDriveFileActionCall(
          CreateDriveIntentInteractor(repository),
          session.platformUrl,
          switch (action) {
            DriveFileIntentAction.upload => DriveFileAction.upload,
            DriveFileIntentAction.move => DriveFileAction.move,
          },
        ),
      );
      return DriveIntent(
        intentId: intent.intentId,
        intentUrl: intent.intentUrl,
        client: intent.client,
      );
    } on DioException catch (e) {
      _log(action, '${e.type.name}, ${e.response?.statusCode}');
      throw const DriveIntentFailed();
    } on WorkplaceExchangeTokenException {
      _log(action, 'exchange failed');
      throw const DriveIntentFailed();
    } on DriveIntentWithoutService {
      _log(action, 'no service');
      throw const DriveServiceMissing();
    } on FormatException {
      _log(action, 'unreadable answer');
      throw const DriveIntentFailed();
    }
  }

  void _log(DriveFileIntentAction action, String cause) =>
      Logs().w('DriveFileIntentSourceImpl::${action.name}: $cause');
}
