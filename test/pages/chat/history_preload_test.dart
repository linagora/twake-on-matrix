import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/chat/history_preload.dart';

void main() {
  const viewport = 800.0;

  test('history is asked when the user reaches the edge', () {
    expect(
      shouldPreloadHistory(extentToHistoryEdge: 0, viewportDimension: viewport),
      isTrue,
    );
  });

  test('history is asked before the edge, at 79 % of the screen height', () {
    expect(
      shouldPreloadHistory(
        extentToHistoryEdge: 0.79 * viewport,
        viewportDimension: viewport,
      ),
      isTrue,
    );
  });

  test('history is not asked at exactly 80 % of the screen height', () {
    expect(
      shouldPreloadHistory(
        extentToHistoryEdge: 0.8 * viewport,
        viewportDimension: viewport,
      ),
      isFalse,
    );
  });

  test('history is not asked while the edge is far away', () {
    expect(
      shouldPreloadHistory(
        extentToHistoryEdge: 5000,
        viewportDimension: viewport,
      ),
      isFalse,
    );
  });

  test('history is not asked before the list is laid out', () {
    expect(
      shouldPreloadHistory(extentToHistoryEdge: 0, viewportDimension: 0),
      isFalse,
    );
  });
}
