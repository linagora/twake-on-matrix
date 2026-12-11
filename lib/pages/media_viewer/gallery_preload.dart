import 'package:matrix/matrix.dart';

/// Directions to load when [page] is within [margin] of an end of the gallery.
/// Direction.f is the start of the list (newest), Direction.b the end (oldest).
Set<Direction> galleryPreloadDirections({
  required int page,
  required int length,
  int margin = 3,
}) {
  if (page < 0 || length == 0) return {};
  return {
    if (page <= margin) Direction.f,
    if (page >= length - 1 - margin) Direction.b,
  };
}
