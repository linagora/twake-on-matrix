class YoutubeVideoLink {
  const YoutubeVideoLink();

  static const String _shortLinkHost = 'youtu.be';

  static const Set<String> _hosts = {
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'music.youtube.com',
  };

  bool matches(String? link) {
    final uri = Uri.tryParse(link ?? '');
    if (uri == null) return false;
    final isShortLink = uri.host == _shortLinkHost;
    if (!isShortLink && !_hosts.contains(uri.host)) return false;
    final segments = uri.path.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return false;
    if (isShortLink) return true;
    return switch (segments.first) {
      'watch' => _hasVideoId(uri.query),
      'shorts' || 'live' => segments.length > 1,
      _ => false,
    };
  }

  bool _hasVideoId(String query) =>
      query.split('&').any((p) => p.length > 2 && p.startsWith('v='));
}
