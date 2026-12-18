import 'dart:io';

import 'package:hive/hive.dart';

/// Deletes the files of the [BoxCollection] [name] stored in [path].
///
/// hive 2.2.3's `BoxCollection.deleteFromDisk` passes the bare box names and
/// deletes nothing. A box is the file `<name>_<box>` in `path + collection`,
/// joined without a separator, where the collection is [name] for a lazy box
/// and the box name itself for a preloaded one; the collection also keeps a
/// `<name>_bad_keys` box in [path].
Future<void> deleteHiveCollectionFiles(
  String name,
  Iterable<String> boxNames,
  String path,
) async {
  final root = path.endsWith(Platform.pathSeparator)
      ? path.substring(0, path.length - 1)
      : path;
  await Hive.deleteBoxFromDisk('${name}_bad_keys', path: root);
  for (final box in boxNames) {
    for (final collection in {name, box}) {
      await Hive.deleteBoxFromDisk('${name}_$box', path: '$root$collection');
    }
  }
}
