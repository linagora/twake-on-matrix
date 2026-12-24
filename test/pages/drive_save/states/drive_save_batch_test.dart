import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/domain/drive/entities/drive_attachment_ref.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/pages/drive_save/states/drive_save_batch.dart';

import '../../../domain/drive/support/fake_drive_save.dart';

const _album = DriveAttachmentRef(roomId: '!room:example.org', eventId: r'$3');
const _savedReport = DriveSavedFile(fileId: 'file-2', name: 'report.pdf');

void main() {
  test('a later batch adds its results to the earlier ones', () {
    final earlier = DriveSaveBatch(
      saved: {photo: savedPhoto},
      unconfirmed: [_album],
    );
    final later = DriveSaveBatch(failed: {report: DriveSaveFailure.driveFull});

    expect(
      earlier.followedBy(later),
      DriveSaveBatch(
        saved: {photo: savedPhoto},
        failed: {report: DriveSaveFailure.driveFull},
        unconfirmed: [_album],
      ),
    );
  });

  test('a later result of the same attachment takes the place of the '
      'earlier one', () {
    final earlier = DriveSaveBatch(
      failed: {photo: DriveSaveFailure.rejected},
      unconfirmed: [report],
      saved: {_album: _savedReport},
    );
    final later = DriveSaveBatch(
      saved: {photo: savedPhoto, report: _savedReport},
      unconfirmed: [_album],
    );

    expect(
      earlier.followedBy(later),
      DriveSaveBatch(
        saved: {photo: savedPhoto, report: _savedReport},
        unconfirmed: [_album],
      ),
    );
  });
}
