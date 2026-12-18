class ExpiredMutesNotLiftedException implements Exception {
  const ExpiredMutesNotLiftedException(this.causes);

  final Map<String, Object> causes;

  @override
  String toString() =>
      'ExpiredMutesNotLiftedException: '
      '${[for (final MapEntry(:key, :value) in causes.entries) '$key: $value'].join('; ')}';
}
