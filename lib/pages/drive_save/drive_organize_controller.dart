import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/drive/entities/drive_move_request.dart';
import 'package:twake_chat/domain/drive/entities/drive_organize_outcome.dart';
import 'package:twake_chat/domain/drive/entities/drive_save_outcome.dart';
import 'package:twake_chat/domain/drive/exceptions/drive_exception.dart';
import 'package:twake_chat/domain/drive/services/drive_run.dart';
import 'package:twake_chat/domain/drive/usecases/organize_drive_file_usecase.provider.dart';
import 'package:twake_chat/pages/drive_save/states/drive_organize_state.dart';
import 'package:twake_chat/providers/active_user_id_provider.dart';
import 'package:twake_chat/providers/app_log_provider.dart';
import 'package:twake_chat/providers/drive_session_provider.dart';

part 'drive_organize_controller.g.dart';

@Riverpod(keepAlive: true)
class DriveOrganizeController extends _$DriveOrganizeController {
  final _folderChoices = <DriveMoveRequest, Completer<DriveOrganizeOutcome>>{};
  DriveRun? _run;
  String? _userId;

  @override
  DriveOrganizeState build() {
    _userId = ref.watch(activeUserIdProvider);
    final account = ref.container.listen(
      activeUserIdProvider,
      (_, _) => ref.invalidateSelf(),
    );
    ref.onDispose(account.close);
    ref.onDispose(_cancelRun);
    return const DriveOrganizeState.idle();
  }

  Future<void> organize(List<DriveSavedFile> files) async {
    if (_run != null || files.isEmpty) return;
    late final DriveRun run;
    run = DriveRun(
      obtainSession: () async => _session(run).obtain(),
      renewSession: () async => _session(run).renew(),
    );
    _run = run;
    _show(run, DriveOrganizeState.openingFolders(files));
    DriveOrganizeState last = DriveOrganizeState.notOrganized(files);
    try {
      last = await _organizeIn(run, files);
    } finally {
      _show(run, last, isLast: true);
    }
  }

  Future<DriveOrganizeState> _organizeIn(
    DriveRun run,
    List<DriveSavedFile> files,
  ) async {
    final log = ref.read(appLogProvider);
    final outcome = await ref
        .read(organizeDriveFileUseCaseProvider)
        .execute(
          files,
          run: run,
          chooseFolder: (request) => _chooseFolder(run, request),
        );
    return switch (outcome) {
      DriveOrganized(:final file, :final count) when count < files.length =>
        DriveOrganizeState.organizedWithReplacement(
          file,
          count: count,
          total: files.length,
        ),
      DriveOrganized(:final file, :final count) => DriveOrganizeState.organized(
        file,
        count: count,
      ),
      DriveOrganizeFailed(:final cause) => _notOrganized(files, cause, log),
      DriveOrganizeUnknown() => DriveOrganizeState.unconfirmed(
        count: files.length,
      ),
      DriveOrganizeCancelled() => const DriveOrganizeState.idle(),
    };
  }

  DriveOrganizeState _notOrganized(
    List<DriveSavedFile> files,
    Exception cause,
    AppLog log,
  ) {
    log.warning('DriveOrganizeController::organize', cause);
    return DriveOrganizeState.notOrganized(files);
  }

  void _show(DriveRun run, DriveOrganizeState next, {bool isLast = false}) {
    if (!_isCurrent(run)) return;
    if (isLast) _run = null;
    state = next;
  }

  void completeOrganize(
    DriveMoveRequest request,
    DriveOrganizeOutcome outcome,
  ) => _folderChoices.remove(request)?.complete(outcome);

  DriveSessionNotifier _session(DriveRun run) {
    if (!_isCurrent(run)) throw const DriveSessionSuperseded();
    return ref.read(driveSessionProvider.notifier);
  }

  Future<DriveOrganizeOutcome> _chooseFolder(
    DriveRun run,
    DriveMoveRequest request,
  ) async {
    if (!_isCurrent(run)) return const DriveOrganizeCancelled();
    final choice = Completer<DriveOrganizeOutcome>();
    _folderChoices[request] = choice;
    _show(run, DriveOrganizeState.choosingFolder(request));
    return choice.future;
  }

  bool _isCurrent(DriveRun run) =>
      ref.mounted &&
      ref.read(activeUserIdProvider) == _userId &&
      identical(_run, run);

  void _cancelRun() {
    _run?.cancellation.cancel();
    _run = null;
    _folderChoices.clear();
  }
}
