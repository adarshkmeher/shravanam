import 'package:flutter_test/flutter_test.dart';
import 'package:shravanam/core/lecture_links.dart';

void main() {
  const path = '/lectures/A & B + 50% # कृष्ण.mp3';
  test('shared HTTPS link round-trips catalog paths', () {
    expect(LectureLinks.parse(LectureLinks.forPath(path).toString()), path);
  });
  test('Android intent custom URI round-trips catalog paths', () {
    final uri = Uri(scheme: 'shravanam', host: 'listen', queryParameters: {'path': path});
    expect(LectureLinks.parse(uri.toString()), path);
  });
  test('rejects foreign hosts, malformed and ambiguous paths', () {
    for (final value in [
      'https://evil.example/listen?path=/test.mp3',
      'shravanam://other?path=/test.mp3',
      'shravanam://listen?path=/a.mp3&path=/b.mp3',
      'shravanam://listen?path=//evil.example/a.mp3',
      'shravanam://listen?path=/a/../b.mp3',
      'shravanam://listen?path=/a%00.mp3',
      'shravanam://listen?path=/a.mp3#fragment',
      'shravanam://listen?path=/a.html',
      'not a link',
    ]) {
      expect(LectureLinks.parse(value), isNull, reason: value);
    }
  });
}
