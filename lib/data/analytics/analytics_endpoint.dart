/// The side service of the well-known: `app.twake.chat.side_service`, or the
/// former `assistants`. Null when there is none, which turns analytics off.
Uri? analyticsBaseUrl(Map<String, Object?> wellKnown) {
  final chat = wellKnown['app.twake.chat'];
  if (chat is! Map) return null;
  for (final key in const ['side_service', 'assistants']) {
    final section = chat[key];
    final raw = section is Map ? section['base_url'] : null;
    if (raw is! String || raw.isEmpty) continue;
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.hasScheme && uri.hasAuthority) return uri;
  }
  return null;
}
