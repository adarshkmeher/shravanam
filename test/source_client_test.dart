import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shravanam/data/source_client.dart';

/// The source site has no API, so these tests run the parser against real
/// pages saved from it, plus deliberately mangled variants — the parser has to
/// survive cosmetic markup changes without breaking the app.
void main() {
  String fixture(String name) =>
      latin1.decode(File('test/fixtures/$name').readAsBytesSync());

  const topicRoot =
      '/01_-_Srila_Prabhupada/01_-_Lectures/01_-_English/01_-_Topic_wise';

  group('file listings', () {
    late ListingPage page;

    setUp(() {
      page = SourceClient.parseListing(
        '$topicRoot/Arrival_Address',
        fixture('listing_files.html'),
      );
    });

    test('finds mp3 files with their sizes', () {
      expect(page.files.length, greaterThan(20));
      final first = page.files.first;
      expect(first.$1, endsWith('.mp3'));
      expect(first.$1, startsWith('$topicRoot/Arrival_Address/'));
      expect(first.$2, greaterThan(100000));
    });

    test('does not list sibling folders as children', () {
      // The page's navigation dropdown links to every sibling topic; none of
      // those are children of this folder.
      expect(page.folders, isEmpty);
    });

    test('never returns the same file twice', () {
      final paths = page.files.map((f) => f.$1).toList();
      expect(paths.toSet().length, paths.length);
    });

    test('parses megabyte and kilobyte sizes correctly', () {
      final aligarh = page.files.firstWhere((f) => f.$1.contains('Aligarh'));
      expect(aligarh.$2, closeTo(5.22 * 1024 * 1024, 1024 * 10));
      final atlanta = page.files.firstWhere((f) => f.$1.contains('Atlanta'));
      expect(atlanta.$2, closeTo(399 * 1024, 1024));
    });
  });

  group('folder listings', () {
    late ListingPage page;

    setUp(() {
      page = SourceClient.parseListing(topicRoot, fixture('listing_folders.html'));
    });

    test('finds the topic folders with readable names', () {
      final names = page.folders.map((f) => f.$2).toList();
      expect(names, contains('Bhagavad Gita'));
      expect(names, contains('Morning Walk'));
      expect(names, contains('Srimad Bhagavatam'));
      expect(page.folders.length, 16);
    });

    test('each folder is listed once despite repeated links', () {
      final paths = page.folders.map((f) => f.$1).toList();
      expect(paths.toSet().length, paths.length);
    });

    test('captures the file-count hint where the site gives one', () {
      final walk = page.folders.firstWhere((f) => f.$2 == 'Morning Walk');
      expect(SourceClient.parseCountHint(walk.$3), 339);
    });

    test('ignores links to parent and unrelated folders', () {
      for (final folder in page.folders) {
        expect(folder.$1.startsWith('$topicRoot/'), isTrue);
        expect(folder.$1.substring(topicRoot.length + 1), isNot(contains('/')));
      }
    });
  });

  group('resilience', () {
    test('a missing folder is reported, not silently empty', () {
      expect(
        () => SourceClient.parseListing('/nope', fixture('not_found.html')),
        throwsA(isA<SourceException>()),
      );
    });

    test('survives changes to attribute quoting and casing', () {
      final mangled = fixture('listing_files.html')
          .replaceAll('<a href="', '<A HREF="')
          .replaceAll('bgcolor=444444', 'bgcolor="444444" class="row"');
      final page = SourceClient.parseListing('$topicRoot/Arrival_Address', mangled);
      expect(page.files.length, greaterThan(20));
    });

    test('survives the size label disappearing', () {
      final stripped = fixture('listing_files.html').replaceAll('&#183;', '·');
      final page = SourceClient.parseListing('$topicRoot/Arrival_Address', stripped);
      expect(page.files.length, greaterThan(20));
      expect(page.files.first.$2, 0); // unknown size, not a crash
    });

    test('empty markup yields an empty page rather than an error', () {
      final page = SourceClient.parseListing('/some/folder', '<html></html>');
      expect(page.files, isEmpty);
      expect(page.folders, isEmpty);
    });

    test('handles encoded folder paths', () {
      const html = '<a href=index.php?q=f&amp;f=%2Fa%2Fb%20c>B C</a>';
      final page = SourceClient.parseListing('/a', html);
      expect(page.folders.single.$1, '/a/b c');
    });
  });

  group('request building', () {
    test('folder URLs encode the path as a query parameter', () {
      final client = SourceClient();
      final uri = client.folderUri(topicRoot);
      expect(uri.host, 'audio.iskcondesiretree.com');
      expect(uri.queryParameters['f'], topicRoot);
      client.close();
    });
  });
}
