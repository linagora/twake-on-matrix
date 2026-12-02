class ManagedSpaceAliasPolicy {
  const ManagedSpaceAliasPolicy();

  static const String _prefix = '#twake-space-';

  bool isManaged(String? alias) => alias != null && alias.startsWith(_prefix);
}
