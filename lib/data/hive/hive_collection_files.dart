import 'dart:io';

import 'package:hive/hive.dart';
import 'package:matrix/matrix.dart';

bool isUndecodableHiveContent(Object error) => switch (error) {
  HiveError(:final message) =>
    message.startsWith('Cannot read, unknown typeId') ||
        message.startsWith('Unsupported key type'),
  ArgumentError() || FormatException() => true,
  _ => false,
};

Future<T> openDroppingUndecodableBox<T>(
  String name,
  Future<T> Function() open, {
  String? path,
}) async {
  try {
    return await open();
  } catch (e, s) {
    if (!isUndecodableHiveContent(e) || Hive.isBoxOpen(name)) rethrow;
    Logs().w('Undecodable Hive box $name, starting it empty', e, s);
    await _deleteBox(name, path: path);
    return open();
  }
}

Future<void> deleteHiveCollectionFiles(
  String name,
  Iterable<String> boxNames,
  String path,
) async {
  final root = path.endsWith(Platform.pathSeparator)
      ? path.substring(0, path.length - 1)
      : path;
  await _deleteBox('${name}_bad_keys', path: root);
  for (final box in boxNames) {
    for (final collection in {name, box}) {
      await _deleteBox('${name}_$box', path: '$root$collection');
    }
  }
}

Future<void> _deleteBox(String name, {String? path}) async {
  try {
    await Hive.deleteBoxFromDisk(name, path: path);
  } on PathNotFoundException catch (e) {
    Logs().d('Hive already removed a file of $name', e);
  }
}
