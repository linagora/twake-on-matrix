import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_candidate.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_hit.dart';
import 'package:twake_chat/domain/timeline_jump/entities/timeline_jump_target.dart';
import 'package:twake_chat/domain/timeline_jump/exceptions/timeline_jump_exception.dart';
import 'package:twake_chat/domain/timeline_jump/policy/timeline_jump_landing_policy.provider.dart';
import 'package:twake_chat/domain/timeline_jump/usecases/find_timeline_jump_event_usecase.dart';
import 'package:twake_chat/domain/timeline_jump/usecases/find_timeline_jump_event_usecase.provider.dart';
import 'package:twake_chat/generated/l10n/app_localizations.dart';
import 'package:twake_chat/utils/dialog/twake_dialog.dart';
import 'package:twake_chat/utils/twake_snackbar.dart';

mixin ChatTimelineJumpMixin<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  static final DateTime earliestPickableDate = DateTime(2000);

  String? get roomId;

  DateTime? get roomCreationDate;

  List<TimelineJumpCandidate> get timelineJumpCandidates;

  Future<bool> revealTimelineJumpEvent(String eventId);

  Future<void> jumpToDate() async {
    final roomId = this.roomId;
    if (roomId == null) return;
    final useCase = ref.read(findTimelineJumpEventUseCaseProvider);
    final today = DateTime.now();
    final createdAt = roomCreationDate;
    final day = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: createdAt != null && !createdAt.isAfter(today)
          ? createdAt
          : earliestPickableDate,
      lastDate: today,
    );
    if (day == null || !mounted) return;
    await _jumpTo(useCase, roomId, TimelineJumpTarget.day(day));
  }

  Future<void> jumpToStart() async {
    final roomId = this.roomId;
    if (roomId == null) return;
    final useCase = ref.read(findTimelineJumpEventUseCaseProvider);
    await _jumpTo(useCase, roomId, const TimelineJumpTarget.start());
  }

  Future<void> _jumpTo(
    FindTimelineJumpEventUseCase useCase,
    String roomId,
    TimelineJumpTarget target,
  ) async {
    final outcome = await TwakeDialog.showFutureLoadingDialogFullScreen<Object>(
      future: () async {
        try {
          return await useCase.execute(roomId: roomId, target: target);
        } on Exception catch (exception) {
          return exception;
        }
      },
    );
    if (!mounted) return;
    switch (outcome.result ?? outcome.error) {
      case final TimelineJumpHit hit:
        await _land(hit, target);
      case TimelineJumpNoEventException():
        _showNoMessage(target);
      case _:
        TwakeSnackBar.show(context, L10n.of(context)!.oopsSomethingWentWrong);
    }
  }

  Future<void> _land(TimelineJumpHit hit, TimelineJumpTarget target) async {
    final policy = ref.read(timelineJumpLandingPolicyProvider);
    final keepsTheTimeline = await revealTimelineJumpEvent(hit.eventId);
    if (!keepsTheTimeline || !mounted) return;
    final candidates = timelineJumpCandidates;
    final isHitVisible = candidates.any(
      (candidate) => candidate.eventId == hit.eventId && candidate.isVisible,
    );
    if (isHitVisible) return;
    final landingEventId = policy.landingEventId(
      candidates: candidates,
      from: hit.originServerTs,
    );
    if (landingEventId == null) {
      _showNoMessage(target);
      return;
    }
    await revealTimelineJumpEvent(landingEventId);
  }

  void _showNoMessage(TimelineJumpTarget target) {
    final l10n = L10n.of(context)!;
    TwakeSnackBar.show(context, switch (target) {
      TimelineJumpToStart() => l10n.noMessageFound,
      TimelineJumpToDay() => l10n.noMessageOnOrAfterThisDate,
    });
  }
}
