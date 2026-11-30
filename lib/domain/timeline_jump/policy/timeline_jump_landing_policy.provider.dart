import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:twake_chat/domain/timeline_jump/policy/timeline_jump_landing_policy.dart';

part 'timeline_jump_landing_policy.provider.g.dart';

@riverpod
TimelineJumpLandingPolicy timelineJumpLandingPolicy(Ref ref) =>
    const TimelineJumpLandingPolicy();
