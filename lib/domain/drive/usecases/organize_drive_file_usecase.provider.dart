import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_file_intent_source.provider.dart';
import 'package:twake_chat/domain/drive/usecases/organize_drive_file_usecase.dart';

part 'organize_drive_file_usecase.provider.g.dart';

@Riverpod(keepAlive: true)
OrganizeDriveFileUseCase organizeDriveFileUseCase(Ref ref) =>
    OrganizeDriveFileUseCase(ref.watch(driveFileIntentSourceProvider));
