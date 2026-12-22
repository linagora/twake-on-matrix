import 'dart:io';

import 'package:matrix/matrix.dart';
import 'package:path_provider/path_provider.dart';

class NotificationAvatarCache {
  const NotificationAvatarCache(this.directory, {this.maxFiles = 100});

  final Directory directory;
  final int maxFiles;

  static const _partSuffix = '.part';

  static Future<NotificationAvatarCache> open() async {
    final support = await getApplicationSupportDirectory();
    return NotificationAvatarCache(Directory('${support.path}/notiavatars'));
  }

  Future<File?> get(Uri avatar, Future<List<int>?> Function() fetch) async {
    final file = File(
      '${directory.path}/${Uri.encodeComponent(avatar.toString())}',
    );
    if (await file.exists()) return file;
    final bytes = await fetch();
    if (bytes == null) return null;
    await directory.create(recursive: true);
    final part = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}$_partSuffix',
    );
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(file.path);
    await _trim(keep: file);
    return file;
  }

  Future<void> clear() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  Future<void> _trim({required File keep}) async {
    try {
      final others = [
        await for (final entry in directory.list())
          if (entry is File &&
              entry.path != keep.path &&
              !entry.path.endsWith(_partSuffix))
            (file: entry, modified: (await entry.stat()).modified),
      ]..sort((a, b) => a.modified.compareTo(b.modified));
      final excess = others.length - (maxFiles - 1);
      if (excess <= 0) return;
      for (final other in others.take(excess)) {
        await other.file.delete();
      }
    } on FileSystemException catch (e, s) {
      Logs().w('Notification avatar cache not trimmed', e, s);
    }
  }
}
