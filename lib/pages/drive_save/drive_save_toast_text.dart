import 'package:characters/characters.dart';
import 'package:twake_chat/domain/drive/entities/drive_organize_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_batch.dart';

class DriveSaveToastText {
  const DriveSaveToastText();

  static const maxNameLength = 24;

  static const nameHeadLength = 12;

  String ofBatch(L10n l10n, DriveSaveBatch batch) => [
    if (batch.saved.isNotEmpty) l10n.savedToDrive(batch.saved.length),
    ..._ofFailures(l10n, batch.failed.values.toList()),
    if (batch.unconfirmed.isNotEmpty)
      l10n.driveSaveUnconfirmed(batch.unconfirmed.length),
  ].join('\n');

  String ofMoved(L10n l10n, DriveOrganizedFile file, int count) =>
      switch (file.folderName) {
        null => l10n.driveFileOrganized(count),
        final folder when count == 1 => l10n.driveFileMoved(
          _shortName(file.name),
          _folderLabel(l10n, folder),
        ),
        final folder => l10n.driveFilesMoved(count, _folderLabel(l10n, folder)),
      };

  String ofMovedWithReplacement(
    L10n l10n,
    DriveOrganizedFile file, {
    required int count,
    required int total,
  }) => switch (file.folderName) {
    null => l10n.driveFilesOrganizedAfterReplacement(count, total),
    final folder => l10n.driveFilesInFolderAfterReplacement(
      count,
      total,
      _folderLabel(l10n, folder),
    ),
  };

  String _shortName(String name) {
    final letters = name.characters;
    if (letters.length <= maxNameLength) return name;
    return '${letters.take(nameHeadLength)}…'
        '${letters.takeLast(maxNameLength - nameHeadLength - 1)}';
  }

  String _folderLabel(L10n l10n, String folder) =>
      folder == DriveOrganizedFile.rootFolder ? l10n.driveRootFolder : folder;

  List<String> _ofFailures(L10n l10n, List<DriveSaveFailure> failures) =>
      switch (failures) {
        [] => const [],
        [final failure] => [_ofFailure(l10n, failure, count: 1)],
        _ => [
          l10n.driveFilesNotSaved(failures.length),
          if (failures.toSet().length == 1)
            _ofFailure(l10n, failures.first, count: failures.length),
        ],
      };

  String _ofFailure(
    L10n l10n,
    DriveSaveFailure failure, {
    required int count,
  }) => switch (failure) {
    DriveSaveFailure.attachmentUnavailable => l10n.driveSaveFileUnavailable,
    DriveSaveFailure.tooLarge => l10n.driveSaveTooLarge(count),
    DriveSaveFailure.driveUnreachable => l10n.driveSaveUnreachable,
    DriveSaveFailure.serviceMissing => l10n.driveSaveNotAvailable,
    DriveSaveFailure.driveFull => l10n.driveSaveFull,
    DriveSaveFailure.rejected => l10n.driveSaveFailed,
  };
}
