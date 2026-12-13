import 'package:twake_chat/domain/model/app_twake_information.dart';

Uri? sideServiceUrlOf(Map<String, Object?>? wellKnown) {
  final app = wellKnown?[AppTwakeInformation.appTwakeInformationKey];
  if (app is! Map) return null;
  return _secureUrlOf(app['side_service']) ?? _secureUrlOf(app['assistants']);
}

Uri? _secureUrlOf(Object? service) {
  if (service case {'base_url': final String baseUrl}) {
    final url = Uri.tryParse(baseUrl);
    if (url != null && url.isScheme('https') && url.host.isNotEmpty) return url;
  }
  return null;
}
