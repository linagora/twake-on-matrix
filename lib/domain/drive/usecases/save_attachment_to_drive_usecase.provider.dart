import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_attachment_source.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_file_intent_source.provider.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_upload_source.provider.dart';
import 'package:twake_chat/domain/drive/usecases/save_attachment_to_drive_usecase.dart';

part 'save_attachment_to_drive_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
SaveAttachmentToDriveUseCase saveAttachmentToDriveUseCase(Ref ref) =>
    SaveAttachmentToDriveUseCase(
      attachments: ref.watch(driveAttachmentSourceProvider),
      intents: ref.watch(driveFileIntentSourceProvider),
      uploads: ref.watch(driveUploadSourceProvider),
    );
