import 'package:matrix/matrix.dart';

extension SyncUpdateExtension on SyncUpdate {
  bool get changesPushRules =>
      accountData?.any((event) => event.type == EventTypes.PushRules) ?? false;

  bool changesFullyRead(String roomId) =>
      rooms?.join?[roomId]?.accountData?.any(
        (event) => event.type == ReceiptType.mFullyRead.name,
      ) ??
      false;
}
