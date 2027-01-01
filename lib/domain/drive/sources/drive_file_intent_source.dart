import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';

enum DriveFileIntentAction { upload, move }

abstract interface class DriveFileIntentSource {
  Future<DriveIntent> createFileIntent(
    DriveFileIntentAction action, {
    required DriveSession session,
    required Future<DriveSession> Function() renewSession,
  });
}
