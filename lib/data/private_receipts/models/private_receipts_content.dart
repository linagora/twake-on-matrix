class PrivateReceiptsContent {
  const PrivateReceiptsContent();

  static const type = 'app.twake.chat.private_receipts';

  static const _enabled = 'enabled';

  bool read(Map<String, Object?>? content) =>
      content != null && content.isNotEmpty && content[_enabled] != false;

  Map<String, Object?> write({required bool enabled}) => {_enabled: enabled};
}
