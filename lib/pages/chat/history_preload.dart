/// History is on the min scroll side: ask for more before the user hits it.
bool shouldPreloadHistory({
  required double extentToHistoryEdge,
  required double viewportDimension,
}) => viewportDimension > 0 && extentToHistoryEdge < 0.8 * viewportDimension;
