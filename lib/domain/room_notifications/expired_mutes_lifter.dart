import 'package:twake_chat/domain/room_notifications/exceptions/expired_mutes_not_lifted_exception.dart';
import 'package:twake_chat/domain/room_notifications/usecases/lift_expired_mutes_usecase.dart';

class ExpiredMutesLifter {
  ExpiredMutesLifter(
    this._liftExpiredMutes, {
    required this.onFailure,
    this.backoff = const Duration(minutes: 5),
    this.unexpectedBackoff = const Duration(minutes: 1),
  });

  final LiftExpiredMutesUseCase _liftExpiredMutes;
  final void Function(Object error, StackTrace stackTrace) onFailure;
  final Duration backoff;
  final Duration unexpectedBackoff;

  bool _isLifting = false;
  final Map<String, DateTime> _retryAfter = {};
  DateTime? _pausedUntil;

  Future<void> run(DateTime now) async {
    if (_isLifting) return;
    if (_pausedUntil case final until? when now.isBefore(until)) return;
    _isLifting = true;
    _retryAfter.removeWhere((_, retryAt) => !now.isBefore(retryAt));
    try {
      await _liftExpiredMutes.execute(now, skipping: _retryAfter.keys.toSet());
    } on ExpiredMutesNotLiftedException catch (e, s) {
      for (final roomId in e.causes.keys) {
        _retryAfter[roomId] = now.add(backoff);
      }
      onFailure(e, s);
    } catch (e, s) {
      _pausedUntil = now.add(unexpectedBackoff);
      onFailure(e, s);
    } finally {
      _isLifting = false;
    }
  }
}
