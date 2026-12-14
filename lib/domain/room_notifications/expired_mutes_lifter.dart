import 'package:twake_chat/domain/room_notifications/usecases/lift_expired_mutes_usecase.dart';

class ExpiredMutesLifter {
  ExpiredMutesLifter(
    this._liftExpiredMutes, {
    required this.onFailure,
    this.backoff = const Duration(minutes: 5),
  });

  final LiftExpiredMutesUseCase _liftExpiredMutes;
  final void Function(Object error, StackTrace stackTrace) onFailure;
  final Duration backoff;

  bool _isLifting = false;
  DateTime? _retryAfter;

  Future<void> run(DateTime now) async {
    if (_isLifting) return;
    if (_retryAfter case final retryAfter? when now.isBefore(retryAfter)) {
      return;
    }
    _isLifting = true;
    try {
      await _liftExpiredMutes.execute(now);
      _retryAfter = null;
    } catch (e, s) {
      _retryAfter = now.add(backoff);
      onFailure(e, s);
    } finally {
      _isLifting = false;
    }
  }
}
