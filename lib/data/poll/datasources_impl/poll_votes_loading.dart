import 'package:matrix/matrix.dart';
import 'package:twake_chat/domain/poll/entities/poll_votes_load.dart';

class PollVotesLoading {
  PollVotesLoading({
    required Future<PollVotesLoad> Function(Room room) load,
    required void Function() onLoaded,
  }) : _load = load,
       _onLoaded = onLoaded;

  static const maxRetries = 3;

  final Future<PollVotesLoad> Function(Room room) _load;
  final void Function() _onLoaded;

  var _state = PollVotesLoad.loading;
  var _loadsWanted = 0;
  var _retriesLeft = maxRetries;

  PollVotesLoad get state => _state;

  Future<void> run(Room room) async {
    if (_loadsWanted++ > 0) return;
    try {
      while (_loadsWanted > 0) {
        _state = await _load(room);
        if (_state == PollVotesLoad.complete) _retriesLeft = maxRetries;
        _onLoaded();
        _loadsWanted = _loadsWanted > 1 ? 1 : 0;
      }
    } finally {
      _loadsWanted = 0;
    }
  }

  Future<void> afterSync(Room room, {required bool hasGap}) async {
    if (hasGap) return run(room);
    if (_loadsWanted > 0 || _state != PollVotesLoad.incomplete) return;
    if (_retriesLeft == 0) return;
    _retriesLeft--;
    return run(room);
  }
}
