import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/pages/media_viewer/gallery_preload.dart';

const none = (newer: false, older: false);
const newerOnly = (newer: true, older: false);
const olderOnly = (newer: false, older: true);
const both = (newer: true, older: true);

void main() {
  // Page 0 is the newest media (newer loads it), the last page is the oldest
  // (older loads it).
  test('the middle of a long gallery loads nothing', () {
    expect(galleryPreloadDirections(page: 20, length: 40), none);
  });

  test('3 pages before the newest edge loads newer media', () {
    expect(galleryPreloadDirections(page: 3, length: 40), newerOnly);
  });

  test('4 pages from the newest edge loads nothing yet', () {
    expect(galleryPreloadDirections(page: 4, length: 40), none);
  });

  test('the newest page loads newer media', () {
    expect(galleryPreloadDirections(page: 0, length: 40), newerOnly);
  });

  test('3 pages before the oldest edge loads older media', () {
    expect(galleryPreloadDirections(page: 36, length: 40), olderOnly);
  });

  test('4 pages from the oldest edge loads nothing yet', () {
    expect(galleryPreloadDirections(page: 35, length: 40), none);
  });

  test('the oldest page loads older media', () {
    expect(galleryPreloadDirections(page: 39, length: 40), olderOnly);
  });

  test('a short gallery loads both directions', () {
    expect(galleryPreloadDirections(page: 1, length: 4), both);
  });

  test('a custom margin is honoured', () {
    expect(galleryPreloadDirections(page: 5, length: 40, margin: 5), newerOnly);
    expect(galleryPreloadDirections(page: 5, length: 40, margin: 4), none);
  });

  test('page -1 (not initialised) loads nothing', () {
    expect(galleryPreloadDirections(page: -1, length: 40), none);
  });

  test('an empty gallery loads nothing', () {
    expect(galleryPreloadDirections(page: 0, length: 0), none);
  });
}
