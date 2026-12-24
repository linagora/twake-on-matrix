import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:twake_chat/domain/drive/entities/drive_move_request.dart';
import 'package:twake_chat/domain/drive/entities/drive_organize_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';

part 'drive_organize_state.freezed.dart';

@freezed
sealed class DriveOrganizeState with _$DriveOrganizeState {
  const factory DriveOrganizeState.idle() = DriveOrganizeIdle;

  const factory DriveOrganizeState.openingFolders(List<DriveSavedFile> files) =
      DriveOrganizeOpeningFolders;

  const factory DriveOrganizeState.choosingFolder(DriveMoveRequest request) =
      DriveOrganizeChoosingFolder;

  const factory DriveOrganizeState.organized(
    DriveOrganizedFile file, {
    required int count,
  }) = DriveOrganizeSucceeded;

  const factory DriveOrganizeState.organizedWithReplacement(
    DriveOrganizedFile file, {
    required int count,
    required int total,
  }) = DriveOrganizeReplacedFiles;

  const factory DriveOrganizeState.notOrganized(List<DriveSavedFile> files) =
      DriveOrganizeUnsuccessful;

  const factory DriveOrganizeState.unconfirmed({required int count}) =
      DriveOrganizeUnconfirmed;
}
