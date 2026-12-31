import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:matrix/matrix.dart';
import 'package:path/path.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:twake_chat/utils/secure_storage.dart';

const hiveCipherStorageKey = 'hive_encryption_key';

/// The key could not be read this time, and the database holds data that only
/// this key opens.
class HiveKeyUnavailableException implements Exception {
  const HiveKeyUnavailableException(this.cause);

  final Object cause;

  @override
  String toString() => 'HiveKeyUnavailableException: $cause';
}

/// The cipher of the database stored in [files], or null to open it in clear.
///
/// Hive empties an encrypted file that it opens without its key. A failed read
/// of the key therefore throws [HiveKeyUnavailableException] while the files
/// hold data, unless [erasing] says that the caller is about to clear them.
Future<HiveCipher?> openHiveCipher(
  HiveCollectionFiles files, {
  bool erasing = false,
}) async {
  if (PlatformInfos.isIOS) return null;
  try {
    return await (_loading ??= _loadCipher().whenComplete(
      () => _loading = null,
    ));
  } catch (e, s) {
    if (!erasing && await files.holdEncryptedData()) {
      Error.throwWithStackTrace(HiveKeyUnavailableException(e), s);
    }
    Logs().w('Unable to init Hive encryption', e, s);
    return null;
  }
}

/// The databases share one key: two that open together must not each replace it.
Future<HiveCipher?>? _loading;

Future<HiveCipher?> _loadCipher() async {
  try {
    final key = await secureStorage.read(key: hiveCipherStorageKey);
    if (key != null) return HiveAesCipher(base64Url.decode(key));
  } catch (e, s) {
    if (!_isLostForGood(e)) rethrow;
    Logs().w('The Hive key is lost for good, replacing it', e, s);
    await secureStorage.delete(key: hiveCipherStorageKey);
  }
  return _createCipher();
}

/// Android can no longer decrypt the stored key, or the stored key is not one.
bool _isLostForGood(Object error) => switch (error) {
  FormatException() || ArgumentError() => true,
  PlatformException(:final message, :final details) => [
    'BadPaddingException',
    'AEADBadTagException',
  ].any('$message $details'.contains),
  _ => false,
};

Future<HiveCipher?> _createCipher() async {
  // Do not create a buggy secure storage for new Linux users.
  if (Platform.isLinux) return null;
  try {
    await secureStorage.write(
      key: hiveCipherStorageKey,
      value: base64UrlEncode(Hive.generateSecureKey()),
    );
    // On some devices a key that was just written still does not exist.
    final key = await secureStorage.read(key: hiveCipherStorageKey);
    return key == null ? null : HiveAesCipher(base64Url.decode(key));
  } catch (e, s) {
    Logs().w('Unable to create the Hive key', e, s);
    return null;
  }
}

/// The files of the Hive collection [name] in [path].
class HiveCollectionFiles {
  const HiveCollectionFiles(this.name, this.path);

  final String name;
  final String path;

  Future<bool> holdEncryptedData() async {
    for (final file in await _boxes()) {
      if (_holdsEncryptedEntries(await file.readAsBytes())) return true;
    }
    return false;
  }

  /// Only for a collection that is not open.
  Future<void> delete() async {
    for (final file in await _boxes()) {
      await file.delete();
    }
  }

  /// Hive stores a box opened at launch in `<path><box>/<name>_<box>.hive`, and
  /// one opened on demand in `<path><name>/<name>_<box>.hive`.
  Future<List<File>> _boxes() async {
    final parent = Directory(path).parent;
    if (!await parent.exists()) return const [];
    return parent
        .list()
        .where((folder) => folder is Directory && folder.path.startsWith(path))
        .asyncExpand((folder) => (folder as Directory).list())
        .where((file) => file is File)
        .cast<File>()
        .where((file) {
          final folder = dirname(file.path).substring(path.length);
          final prefix = folder == name ? '${name}_' : '${name}_$folder.';
          return basename(file.path).startsWith(prefix);
        })
        .where((file) => extension(file.path).startsWith('.hive'))
        .toList();
  }
}

/// The schema version, the only entry left once an account has been migrated.
const _versionEntry = '\x01\x07version';

bool _holdsEncryptedEntries(Uint8List bytes) {
  if (_isInClear(bytes)) return false;
  final entries = <String>{};
  for (final (:keyStart, :valueStart, :valueEnd) in _frames(bytes)) {
    final key = String.fromCharCodes(bytes, keyStart, valueStart);
    // A frame without a value deletes its key.
    valueStart == valueEnd ? entries.remove(key) : entries.add(key);
  }
  return entries.any((key) => key != _versionEntry);
}

/// The key of the cipher seeds the checksums, so a plain one means no cipher.
bool _isInClear(Uint8List bytes) {
  final first = _frames(bytes).firstOrNull;
  if (first == null) return false;
  final checksum = ByteData.sublistView(bytes, first.valueEnd);
  return _crc32(bytes, first.valueEnd) == checksum.getUint32(0, Endian.little);
}

typedef _Frame = ({int keyStart, int valueStart, int valueEnd});

/// A Hive file is a list of frames: length (4 bytes), key in clear, value,
/// checksum (4 bytes).
Iterable<_Frame> _frames(Uint8List bytes) sync* {
  final data = ByteData.sublistView(bytes);
  var start = 0;
  while (start + 10 <= bytes.length) {
    final end = start + data.getUint32(start, Endian.little);
    final keyStart = start + 4;
    final valueStart = keyStart + _keyLength(bytes, keyStart);
    if (end > bytes.length || valueStart > end - 4) return;
    yield (keyStart: keyStart, valueStart: valueStart, valueEnd: end - 4);
    start = end;
  }
}

/// A key is a type byte, then 4 bytes for a number, or a length and a text.
int _keyLength(Uint8List bytes, int start) =>
    bytes[start] == 0 ? 5 : 2 + bytes[start + 1];

int _crc32(Uint8List bytes, int length) {
  var crc = 0xffffffff;
  for (var i = 0; i < length; i++) {
    crc ^= bytes[i];
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 1) == 0 ? crc >> 1 : (crc >> 1) ^ 0xedb88320;
    }
  }
  return crc ^ 0xffffffff;
}
