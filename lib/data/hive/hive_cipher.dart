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

/// The cipher of the database [name] in [path], or null to open it in clear.
///
/// Hive empties an encrypted file that it opens without its key. A failed read
/// of the key therefore throws [HiveKeyUnavailableException] while the files
/// hold data, unless [erasing] says that the caller is about to clear them.
Future<HiveCipher?> openHiveCipher({
  required String name,
  required String path,
  bool erasing = false,
}) async {
  if (PlatformInfos.isIOS) return null;
  try {
    return await (_loading ??= _loadCipher().whenComplete(
      () => _loading = null,
    ));
  } catch (e, s) {
    if (!erasing && await _holdsEncryptedData(name, path)) {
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

/// Hive stores a box opened at launch in `<path><box>/<name>_<box>.hive`, and
/// one opened on demand in `<path><name>/<name>_<box>.hive`.
Future<bool> _holdsEncryptedData(String name, String path) async {
  final parent = Directory(path).parent;
  if (!await parent.exists()) return false;
  await for (final folder in parent.list()) {
    if (folder is! Directory || !folder.path.startsWith(path)) continue;
    final suffix = folder.path.substring(path.length);
    final prefix = suffix == name ? '${name}_' : '${name}_$suffix.';
    await for (final file in folder.list()) {
      if (file is File &&
          basename(file.path).startsWith(prefix) &&
          const ['.hive', '.hivec'].contains(extension(file.path)) &&
          _holdsEncryptedEntries(await file.readAsBytes())) {
        return true;
      }
    }
  }
  return false;
}

/// The schema version, the only entry left once an account has been migrated.
const _versionEntry = '\x01\x07version';

/// Walks the frames of a Hive file: length (4 bytes), key in clear, value,
/// checksum (4 bytes). A frame without a value deletes its key. The checksum
/// is seeded with the cipher key, so a plain one means a file in clear.
bool _holdsEncryptedEntries(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final entries = <String>{};
  var start = 0;
  while (start + 10 <= bytes.length) {
    final end = start + data.getUint32(start, Endian.little);
    final keyStart = start + 4;
    final valueStart = bytes[keyStart] == 0
        ? keyStart + 5
        : keyStart + 2 + bytes[keyStart + 1];
    final valueEnd = end - 4;
    if (end > bytes.length || valueStart > valueEnd) break;
    if (start == 0 &&
        _crc32(bytes, valueEnd) == data.getUint32(valueEnd, Endian.little)) {
      return false;
    }
    final key = String.fromCharCodes(bytes, keyStart, valueStart);
    valueStart == valueEnd ? entries.remove(key) : entries.add(key);
    start = end;
  }
  return entries.any((key) => key != _versionEntry);
}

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
