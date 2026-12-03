import 'package:flutter_test/flutter_test.dart';
import 'package:twake_chat/presentation/model/media/youtube_video_link.dart';

void main() {
  const youtubeVideoLink = YoutubeVideoLink();

  group('YoutubeVideoLink.matches', () {
    for (final link in [
      'https://www.youtube.com/watch?v=h8htSF9X5sE',
      'https://youtube.com/watch?v=h8htSF9X5sE',
      'https://m.youtube.com/watch?v=h8htSF9X5sE',
      'https://music.youtube.com/watch?v=h8htSF9X5sE',
      'https://www.youtube.com/watch?feature=share&v=h8htSF9X5sE',
      'https://www.youtube.com/shorts/h8htSF9X5sE',
      'https://www.youtube.com/live/h8htSF9X5sE',
      'https://youtu.be/XcOHiGonWwU',
      'https://youtu.be/XcOHiGonWwU?si=g3ZyyGHxLyyACyby',
      'https://www.youtube.com/watch?v=%FF',
    ]) {
      test('GIVEN $link THEN it is a YouTube video link', () {
        expect(youtubeVideoLink.matches(link), isTrue);
      });
    }

    for (final link in [
      null,
      '',
      'not a url',
      'https://example.org/watch?v=h8htSF9X5sE',
      'https://notyoutube.com/watch?v=h8htSF9X5sE',
      'https://www.youtube.com/',
      'https://www.youtube.com/@linagora',
      'https://www.youtube.com/playlist?list=PL1234567890',
      'https://www.youtube.com/watch',
      'https://www.youtube.com/watch?v=',
      'https://www.youtube.com/watch?feature=share&list=PL1234567890',
      'https://www.youtube.com/shorts',
      'https://www.youtube.com/shorts/',
      'https://www.youtube.com/live',
      'https://youtu.be/',
      'https://example.org/%FF',
    ]) {
      test('GIVEN $link THEN it is not a YouTube video link', () {
        expect(youtubeVideoLink.matches(link), isFalse);
      });
    }
  });
}
