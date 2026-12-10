/// The side service of the well-known: `app.twake.chat.side_service`, or the
/// former `assistants`. Only an https address counts, as the OpenID token goes
/// with every request. Null when there is none, which turns analytics off.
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
