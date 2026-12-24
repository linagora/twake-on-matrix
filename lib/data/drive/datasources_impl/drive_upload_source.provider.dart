import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_upload_source_impl.dart';
import 'package:twake_chat/domain/drive/sources/drive_upload_source.dart';
import 'package:twake_drive_picker/ui.dart';

part 'drive_upload_source.provider.g.dart';

@Riverpod(keepAlive: true)
DriveUploadSource driveUploadSource(Ref ref) =>
    const DriveUploadSourceImpl(HeadlessWebViewDriveUploader());
