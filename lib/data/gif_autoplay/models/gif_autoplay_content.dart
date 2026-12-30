class GifAutoplayContent {
  const GifAutoplayContent();

  static const type = 'app.twake.chat.autoplay';

  bool? read(Object? content) => switch (content) {
    {'enabled': final bool enabled} => enabled,
    _ => null,
  };

  Map<String, Object> write({required bool enabled}) => {'enabled': enabled};
}
