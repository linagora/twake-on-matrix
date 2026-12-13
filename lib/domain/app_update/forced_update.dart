/// True when the store version has a higher (major, minor) than the installed
/// one. Patch, `-suffix` and `+build` are ignored; unparseable input is false.
bool isUpdateForced({required String installed, required String store}) {
  final a = _majorMinor(installed);
  final b = _majorMinor(store);
  if (a == null || b == null) return false;
  return b.$1 > a.$1 || (b.$1 == a.$1 && b.$2 > a.$2);
}

(int, int)? _majorMinor(String version) {
  final core = version.split(RegExp('[-+]')).first.split('.');
  if (core.length < 3) return null;
  final major = int.tryParse(core[0]);
  final minor = int.tryParse(core[1]);
  if (major == null || minor == null || int.tryParse(core[2]) == null) {
    return null;
  }
  return (major, minor);
}
