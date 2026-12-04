import 'package:twake_chat/domain/gif/entities/gif.dart';
import 'package:twake_chat/domain/gif/usecases/download_gif_usecase.dart';
import 'package:twake_chat/domain/model/file_info/file_info.dart';
import 'package:twake_chat/domain/model/file_info/image_file_info.dart';
import 'package:twake_chat/domain/model/file_info/pending_file_info.dart';

class GifPendingFile {
  const GifPendingFile();

  static const _gifMimeType = 'image/gif';
  static const _defaultName = 'GIF';
  static const _extensions = {
    'image/gif': 'gif',
    'image/webp': 'webp',
    'image/png': 'png',
    'image/jpeg': 'jpg',
  };

  PendingFileInfo startDownload(Gif gif, DownloadGifUseCase downloadGif) {
    Future<FileInfo> download() async {
      final file = await downloadGif.execute(gif);
      return ImageFileInfo(
        _nameOf(gif, file.mimeType),
        bytes: file.bytes,
        customMimeType: file.mimeType,
        width: gif.width > 0 ? gif.width : null,
        height: gif.height > 0 ? gif.height : null,
      );
    }

    return PendingFileInfo(
      _nameOf(gif, _gifMimeType),
      size: gif.bytes ?? 0,
      customMimeType: _gifMimeType,
      resolved: download(),
      retry: download,
    );
  }

  String _nameOf(Gif gif, String mimeType) {
    final title = gif.title.trim();
    final name = title.isEmpty ? _defaultName : title;
    return '$name.${_extensions[mimeType] ?? 'gif'}';
  }
}
