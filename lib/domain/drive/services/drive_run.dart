import 'package:twake_chat/domain/drive/exceptions/drive_save_exception.dart';
import 'package:twake_chat/domain/model/call/call_cancellation.dart';

class DriveRunCancellation extends CallCancellation {
  Future<T> guard<T>(Future<T> Function() step) async {
    if (isCancelled) throw const DriveRunCancelled();
    return Future.any([
      step(),
      whenCancelled.then((_) => throw const DriveRunCancelled()),
    ]);
  }
}
