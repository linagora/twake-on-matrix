import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/data/drive/datasources_impl/drive_attachment_source_impl.dart';
import 'package:twake_chat/domain/drive/sources/drive_attachment_source.dart';
import 'package:twake_chat/providers/active_matrix_client_provider.dart';

part 'drive_attachment_source.provider.g.dart';

@Riverpod(keepAlive: true)
DriveAttachmentSource driveAttachmentSource(Ref ref) =>
    DriveAttachmentSourceImpl(ref.watch(activeMatrixClientProvider));
