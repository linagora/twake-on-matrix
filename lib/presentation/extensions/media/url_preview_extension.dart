import 'package:twake_chat/domain/model/media/url_preview.dart';
import 'package:twake_chat/presentation/model/media/url_preview_presentation.dart';

extension UrlPreviewExtension on UrlPreview {
  UrlPreviewPresentation toPresentation() {
    return UrlPreviewPresentation(
      description: description,
      title: titlePreview,
      siteName: siteName,
      imageUri: imageUri,
      imageHeight: imageHeight,
      imageWidth: imageWidth,
    );
  }
}
