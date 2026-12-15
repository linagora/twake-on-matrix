Uri? analyticsBaseUrl(Map<String, Object?> wellKnown) {
  final chat = wellKnown['app.twake.chat'];
  if (chat is! Map) return null;
  for (final key in const ['side_service', 'assistants']) {
    final uri = _httpsBaseUrl(chat[key]);
    if (uri != null) return uri;
  }
  return null;
}

Uri? _httpsBaseUrl(Object? section) {
  final raw = section is Map ? section['base_url'] : null;
  if (raw is! String) return null;
  final uri = Uri.tryParse(raw);
  return uri != null && uri.scheme == 'https' && uri.hasAuthority ? uri : null;
}
