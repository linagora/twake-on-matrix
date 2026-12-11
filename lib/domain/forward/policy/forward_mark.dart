class ForwardMark {
  const ForwardMark();

  static const String contentKey = 'app.twake.chat.forwarded';

  static const Set<String> _keys = {
    contentKey,
    'm.forwarded',
    'com.famedly.app.forwarded',
  };

  bool isOn(Map<String, Object?> content) => _keys.any(content.containsKey);

  Map<String, Object?> removeFrom(Map<String, Object?> content) => {
    for (final MapEntry(:key, :value) in content.entries)
      if (!_keys.contains(key)) key: value,
  };

  Map<String, Object?> addTo(Map<String, Object?> content) => {
    ...removeFrom(content),
    contentKey: <String, Object?>{},
  };
}
