import 'dart:io';

import 'package:twake_chat/presentation/extensions/uint8list_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:matrix/matrix.dart';
import 'package:path_provider/path_provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

class SharedFilesBatch {
  const SharedFilesBatch({
    required this.files,
    required this.unreadableCount,
    this.text,
  });

  final List<MatrixFile> files;
  final int unreadableCount;

  final String? text;
}

Future<SharedFilesBatch> readSharedFiles(List<SharedMediaFile> entries) async {
  final files = entries.where((entry) => !entry.isLiteral);
  final readable = files.where(
    (entry) => entry.type != SharedMediaType.unreadable,
  );
  final read = await Future.wait(readable.map(_readOrNull));
  final opened = read.nonNulls.toList();
  return SharedFilesBatch(
    files: opened,
    unreadableCount: files.length - opened.length,
    text: entries.where((entry) => entry.isLiteral).firstOrNull?.path,
  );
}

Future<MatrixFile?> _readOrNull(SharedMediaFile entry) async {
  try {
    return await _readAndDeleteCopy(entry);
  } catch (e, stackTrace) {
    if (e is! Exception && e is! OutOfMemoryError) rethrow;
    Logs().w('readSharedFiles: ${e.runtimeType}', null, stackTrace);
    return null;
  }
}

Future<MatrixFile> _readAndDeleteCopy(SharedMediaFile entry) async {
  try {
    return await entry.toMatrixFile();
  } finally {
    if (PlatformInfos.isAndroid) {
      await Future.wait([entry.path, ?entry.thumbnail].map(_deleteCopy));
    }
  }
}

Future<void> _deleteCopy(String path) async {
  final copy = File(path);
  try {
    final cache = await getTemporaryDirectory();
    const folder = ReceiveSharingIntent.androidSharedFilesFolder;
    if (copy.parent.path != '${cache.path}/$folder') return;
    await copy.delete();
  } on Exception catch (e) {
    Logs().w(
      'readSharedFiles: a shared copy was not deleted, ${e.runtimeType}',
    );
  }
}

extension SharedMediaFileExtension on SharedMediaFile {
  Future<MatrixFile> toMatrixFile() async {
    final bytes = await File(path).readAsBytes();
    final name = path.split("/").last;
    if (type == SharedMediaType.image) {
      final size = await bytes.imageSize;
      return MatrixImageFile(
        bytes: bytes,
        name: name,
        mimeType: mimeType,
        width: size?.width.toInt(),
        height: size?.height.toInt(),
      );
    }
    if (type == SharedMediaType.video) {
      return MatrixVideoFile(
        bytes: bytes,
        name: name,
        duration: duration,
        mimeType: mimeType,
      );
    }
    return MatrixFile(bytes: bytes, name: name, mimeType: mimeType);
  }

  bool get isLiteral => const {
    SharedMediaType.text,
    SharedMediaType.url,
    SharedMediaType.mailto,
  }.contains(type);

  File toFile() {
    return File(path);
  }

  bool isAndroidText() {
    return PlatformInfos.isAndroid && type == SharedMediaType.text;
  }

  bool isIOSTextAndUrl() {
    return PlatformInfos.isIOS &&
        (type == SharedMediaType.text || type == SharedMediaType.url);
  }
}
