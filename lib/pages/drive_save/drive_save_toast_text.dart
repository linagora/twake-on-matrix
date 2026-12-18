import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_batch.dart';

class DriveSaveToastText {
  const DriveSaveToastText();

  String ofBatch(L10n l10n, DriveSaveBatch batch) => [
    if (batch.saved.isNotEmpty) l10n.savedToDrive(batch.saved.length),
    ..._ofFailures(l10n, batch.failed.values.toList()),
    if (batch.unconfirmed.isNotEmpty)
      l10n.driveSaveUnconfirmed(batch.unconfirmed.length),
  ].join('\n');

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
