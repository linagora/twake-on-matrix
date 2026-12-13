/// The ends of the gallery to load when [page] is within [margin] of them:
/// the start of the list is the newest media, its end the oldest.
({bool newer, bool older}) galleryPreloadDirections({
  required int page,
  required int length,
  int margin = 3,
}) {
  if (page < 0 || length == 0) return (newer: false, older: false);
  return (newer: page <= margin, older: page >= length - 1 - margin);
}
