import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:twake_chat/pages/media_viewer/gallery_preload.dart';

void main() {
  // Page 0 is the newest media (Direction.f loads newer), the last page is
  // the oldest (Direction.b loads older).
  test('the middle of a long gallery loads nothing', () {
    expect(galleryPreloadDirections(page: 20, length: 40), isEmpty);
  });

  test('3 pages before the newest edge loads newer media', () {
    expect(galleryPreloadDirections(page: 3, length: 40), {Direction.f});
  });

  test('4 pages from the newest edge loads nothing yet', () {
    expect(galleryPreloadDirections(page: 4, length: 40), isEmpty);
  });

  test('the newest page loads newer media', () {
    expect(galleryPreloadDirections(page: 0, length: 40), {Direction.f});
  });

  test('3 pages before the oldest edge loads older media', () {
    expect(galleryPreloadDirections(page: 36, length: 40), {Direction.b});
  });

  test('4 pages from the oldest edge loads nothing yet', () {
    expect(galleryPreloadDirections(page: 35, length: 40), isEmpty);
  });

  test('the oldest page loads older media', () {
    expect(galleryPreloadDirections(page: 39, length: 40), {Direction.b});
  });

  test('a short gallery loads both directions', () {
    expect(galleryPreloadDirections(page: 1, length: 4), {
      Direction.f,
      Direction.b,
    });
  });

  test('a custom margin is honoured', () {
    expect(galleryPreloadDirections(page: 5, length: 40, margin: 5), {
      Direction.f,
    });
    expect(galleryPreloadDirections(page: 5, length: 40, margin: 4), isEmpty);
  });

  test('page -1 (not initialised) loads nothing', () {
    expect(galleryPreloadDirections(page: -1, length: 40), isEmpty);
  });

  test('an empty gallery loads nothing', () {
    expect(galleryPreloadDirections(page: 0, length: 0), isEmpty);
  });
}
