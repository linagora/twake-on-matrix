import 'dart:io';

import 'package:twake_chat/presentation/extensions/uint8list_extension.dart';
import 'package:twake_chat/utils/platform_infos.dart';
import 'package:matrix/matrix.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

class SharedFilesBatch {
  const SharedFilesBatch({required this.files, required this.unreadableCount});

  final List<MatrixFile> files;
  final int unreadableCount;
}

/// Reads the files of a share. Android sends a caption as an entry of its own:
/// its `path` is the text itself, never a file.
Future<SharedFilesBatch> readSharedFiles(List<SharedMediaFile> entries) async {
  final files = entries.where((entry) => !entry.isLiteral);
  final readable = files.where(
    (entry) => entry.type != SharedMediaType.unreadable,
  );
  return SharedFilesBatch(
    files: await Future.wait(readable.map((entry) => entry.toMatrixFile())),
    unreadableCount: files.length - readable.length,
  );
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

  /// [path] holds the shared text or link, not the path of a file.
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
