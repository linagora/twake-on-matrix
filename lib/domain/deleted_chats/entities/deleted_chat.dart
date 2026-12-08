class DeletedChat {
  const DeletedChat({required this.beforeTs});

  final int beforeTs;

  bool hides(DateTime sentAt) => sentAt.millisecondsSinceEpoch <= beforeTs;
}
