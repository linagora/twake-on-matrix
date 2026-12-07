class Person {
  const Person({required this.matrixId, this.displayName});

  final String matrixId;
  final String? displayName;
}

final _matrixIdPattern = RegExp(r'^@[^:\s]+:[^\s]+$');

extension MatrixIdString on String {
  bool get isMatrixUserId => _matrixIdPattern.hasMatch(this);
}
