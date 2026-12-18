import 'dart:async';

import 'package:twake_chat/domain/drive/entities/drive_attachment_file.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_id_token.dart';
import 'package:twake_chat/domain/drive/entities/drive_intent.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_session.dart';
import 'package:twake_chat/domain/drive/sources/drive_attachment_source.dart';
import 'package:twake_chat/domain/drive/sources/drive_file_intent_source.dart';
import 'package:twake_chat/domain/drive/sources/drive_upload_source.dart';

const photo = DriveAttachmentRef(roomId: '!room:example.org', eventId: r'$1');
const report = DriveAttachmentRef(roomId: '!room:example.org', eventId: r'$2');
const photoFile = DriveAttachmentFile(
  path: '/tmp/photo.png',
  name: 'photo.png',
  mimeType: 'image/png',
);
const savedPhoto = DriveSavedFile(fileId: 'file-1', name: 'photo (1).png');

DriveSession driveSession(String token) => DriveSession(
  idToken: DriveIdToken(value: token, expiresAt: DateTime.utc(2030)),
  platformUrl: Uri.parse('https://alice.twake.example'),
);

DriveIntent driveIntent(String id) => DriveIntent(
  intentId: id,
  intentUrl: Uri.parse('https://alice-drive.twake.example/$id'),
);

class FakeAttachmentSource implements DriveAttachmentSource {
  Future<DriveAttachmentFile> Function() onFetch = () async => photoFile;
  Future<void> Function() onRelease = () async {};
  final fetched = <DriveAttachmentRef>[];
  final released = <DriveAttachmentFile>[];
  DriveRunCancellation? cancellation;
  Duration? idleLimit;

  @override
  Future<DriveAttachmentFile> fetchToLocalFile(
    DriveAttachmentRef attachment, {
    required DriveRunCancellation cancellation,
    required Duration idleLimit,
  }) {
    fetched.add(attachment);
    this.idleLimit = idleLimit;
    this.cancellation = cancellation;
    return onFetch();
  }

  @override
  Future<void> release(DriveAttachmentFile file) {
    released.add(file);
    return onRelease();
  }
}

class FakeFileIntentSource implements DriveFileIntentSource {
  late Future<DriveIntent> Function() onCreate = () async =>
      driveIntent('intent-${actions.length}');
  final actions = <DriveFileIntentAction>[];
  final sessions = <DriveSession>[];
  Future<DriveSession> Function()? renewSession;

  @override
  Future<DriveIntent> createFileIntent(
    DriveFileIntentAction action, {
    required DriveSession session,
    required Future<DriveSession> Function() renewSession,
  }) {
    actions.add(action);
    sessions.add(session);
    this.renewSession = renewSession;
    return onCreate();
  }
}

class FakeUploadSource implements DriveUploadSource {
  Future<DriveSaveOutcome> Function() onUpload = () async =>
      const DriveSaved(savedPhoto);
  final uploads = <({DriveAttachmentFile file, DriveIntent intent})>[];
  DriveRunCancellation? cancellation;

  @override
  Future<DriveSaveOutcome> upload(
    DriveAttachmentFile file, {
    required DriveIntent intent,
    required DriveRunCancellation cancellation,
  }) {
    uploads.add((file: file, intent: intent));
    this.cancellation = cancellation;
    return onUpload();
  }
}
