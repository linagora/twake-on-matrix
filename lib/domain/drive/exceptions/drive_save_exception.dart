sealed class DriveSaveException implements Exception {
  const DriveSaveException();
}

final class DriveServiceMissing extends DriveSaveException {
  const DriveServiceMissing();
}

final class DriveRunCancelled extends DriveSaveException {
  const DriveRunCancelled();
}

final class DriveAttachmentUnavailable extends DriveSaveException {
  const DriveAttachmentUnavailable();
}

final class DriveAttachmentTooLarge extends DriveSaveException {
  const DriveAttachmentTooLarge();
}
