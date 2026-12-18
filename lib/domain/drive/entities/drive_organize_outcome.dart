import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:path/path.dart' show posix;

part 'drive_organize_outcome.freezed.dart';

@freezed
abstract class DriveOrganizedFile with _$DriveOrganizedFile {
  const DriveOrganizedFile._();

  const factory DriveOrganizedFile({
    required String name,
    required String path,
  }) = _DriveOrganizedFile;

  static const rootFolder = '/';

  String? get folderName =>
      path.isEmpty ? null : posix.basename(posix.dirname(path));
}

sealed class DriveOrganizeOutcome {
  const DriveOrganizeOutcome();
}

final class DriveOrganized extends DriveOrganizeOutcome {
  const DriveOrganized(this.file, {required this.count});

  final DriveOrganizedFile file;
  final int count;
}

final class DriveOrganizeCancelled extends DriveOrganizeOutcome {
  const DriveOrganizeCancelled();
}

final class DriveOrganizeFailed extends DriveOrganizeOutcome {
  const DriveOrganizeFailed(this.cause);

  final Exception cause;
}

final class DriveOrganizeUnknown extends DriveOrganizeOutcome {
  const DriveOrganizeUnknown();
}
