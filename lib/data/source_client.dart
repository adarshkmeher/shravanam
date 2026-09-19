import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'models.dart';

/// Result of parsing one directory listing page.
class ListingPage {
  ListingPage({required this.path, required this.folders, required this.files});

  final String path;

  /// (path, display name, "12 files" style hint)
  final List<(String, String, String?)> folders;

  /// (path, size in bytes)
  final List<(String, int)> files;
}

class SourceException implements Exception {
  SourceException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// Talks to audio.iskcondesiretree.com.
///
/// The site has no API: it renders 1990s-style HTML tables. This parser keys
/// off the two link shapes that carry meaning (`index.php?q=f&f=…` for folders
/// and direct `.mp3` hrefs for files) rather than table structure, so cosmetic
/// markup changes do not break it. Every request is bounded by a timeout and
/// retried a few times with backoff; failures surface as [SourceException]
/// rather than crashing callers.
class SourceClient {
  SourceClient({HttpClient? client, this.delay = const Duration(milliseconds: 250)})
      : _client = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 15));

  final HttpClient _client;

  /// Pause between sequential requests, so a full refresh stays polite.
  final Duration delay;

  static const _userAgent =
      'Shravanam/1.0 (Android; personal listening app; +https://audio.iskcondesiretree.com)';

  DateTime _lastRequest = DateTime.fromMillisecondsSinceEpoch(0);

  Uri folderUri(String path) => Uri.parse(
        '${Source.origin}/index.php?q=f&f=${Uri.encodeQueryComponent(path)}',
      );

  Future<String> _get(Uri uri, {int attempts = 3}) async {
    Object? lastError;
    for (var i = 0; i < attempts; i++) {
      final since = DateTime.now().difference(_lastRequest);
      if (since < delay) await Future<void>.delayed(delay - since);
      _lastRequest = DateTime.now();
      try {
        final req = await _client.getUrl(uri);
        req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
        req.headers.set(HttpHeaders.acceptHeader, 'text/html');
        final res = await req.close().timeout(const Duration(seconds: 30));
        if (res.statusCode != 200) {
          await res.drain<void>();
          throw SourceException('Server returned ${res.statusCode}',
              statusCode: res.statusCode);
        }
        // The site declares iso-8859-1 and uses it inconsistently; latin1
        // never throws and keeps byte fidelity for the ASCII paths we need.
        return await res.transform(latin1.decoder).join().timeout(
              const Duration(seconds: 60),
            );
      } on SourceException catch (e) {
        lastError = e;
        if (e.statusCode != null && e.statusCode! < 500) rethrow;
      } catch (e) {
        lastError = e;
      }
      await Future<void>.delayed(Duration(milliseconds: 600 * (i + 1)));
    }
    throw SourceException('Could not reach the audio library ($lastError)');
  }

  Future<ListingPage> fetchFolder(String path) async {
    final html = await _get(folderUri(path));
    return parseListing(path, html);
  }

  /// Walks the tree breadth-first from [root], calling [onPage] for each page.
  /// Aborts cleanly if [shouldStop] returns true.
  Future<void> crawl(
    String root, {
    required FutureOr<void> Function(ListingPage page) onPage,
    bool Function()? shouldStop,
    void Function(int done, int queued)? onProgress,
  }) async {
    final queue = <String>[root];
    final seen = <String>{root};
    var done = 0;
    while (queue.isNotEmpty) {
      if (shouldStop?.call() ?? false) return;
      final path = queue.removeAt(0);
      final page = await fetchFolder(path);
      await onPage(page);
      done++;
      for (final f in page.folders) {
        if (seen.add(f.$1)) queue.add(f.$1);
      }
      onProgress?.call(done, queue.length);
    }
  }

  void close() => _client.close(force: true);

  // -------------------------------------------------------------------------
  // Parsing
  // -------------------------------------------------------------------------

  static final _folderRe = RegExp(
    r'''<a\s+href=["']?index\.php\?q=f&(?:amp;)?f=([^\s>"']+)["']?\s*>(.*?)</a>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final _fileRe = RegExp(
    r'''<a\s[^>]*?href=["']?(/[^"'\s>]+?\.(?:mp3|m4a|ogg|wav))["']?[^>]*>(.*?)</a>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final _sizeRe = RegExp(
    r'([\d.]+)&nbsp;(B|KB|MB|GB)\s*&#183;',
    caseSensitive: false,
  );
  static final _tagRe = RegExp(r'<[^>]+>');
  static final _countRe = RegExp(r'\d+\s*(?:&nbsp;|\s)\s*(?:folders?|files?)', caseSensitive: false);

  static int _toBytes(String n, String unit) {
    final v = double.tryParse(n) ?? 0;
    final mult = switch (unit.toUpperCase()) {
      'GB' => 1024 * 1024 * 1024,
      'MB' => 1024 * 1024,
      'KB' => 1024,
      _ => 1,
    };
    return (v * mult).round();
  }

  static String _text(String html) {
    final s = html.replaceAll(_tagRe, '');
    return _unescape(s).trim();
  }

  static String _unescape(String s) => s
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#183;', '·');

  /// Parses a listing page. Throws [SourceException] if the page is the
  /// site's "File not found" placeholder.
  static ListingPage parseListing(String path, String html) {
    if (html.contains('File not found')) {
      throw SourceException('That folder is no longer on the source site.');
    }

    // Folders: several links point at the same folder (icon, name, count);
    // merge them, preferring the one with a real name.
    final folderNames = <String, String>{};
    final folderCounts = <String, String>{};
    final order = <String>[];
    for (final m in _folderRe.allMatches(html)) {
      final raw = m.group(1)!;
      final child = Uri.decodeComponent(raw.replaceAll('+', '%2B'));
      if (!child.startsWith('$path/')) continue;
      final rest = child.substring(path.length + 1);
      if (rest.isEmpty || rest.contains('/')) continue;
      final label = _text(m.group(2)!);
      if (!order.contains(child)) order.add(child);
      if (label.isEmpty) continue;
      if (_countRe.hasMatch(label)) {
        folderCounts[child] = label;
      } else {
        folderNames[child] = label;
      }
    }

    final files = <(String, int)>[];
    final seenFiles = <String>{};
    for (final m in _fileRe.allMatches(html)) {
      final href = Uri.decodeComponent(m.group(1)!.replaceAll('+', '%2B'));
      if (!seenFiles.add(href)) continue;
      // The size label sits in the same row, a little after the link.
      final windowEnd = (m.end + 1600).clamp(0, html.length);
      final sm = _sizeRe.firstMatch(html.substring(m.end, windowEnd));
      files.add((href, sm == null ? 0 : _toBytes(sm.group(1)!, sm.group(2)!)));
    }

    return ListingPage(
      path: path,
      folders: [
        for (final c in order)
          (c, folderNames[c] ?? c.split('/').last, folderCounts[c]),
      ],
      files: files,
    );
  }

  /// Extracts "17 folders" / "46 files" hints into a count, if present.
  static int parseCountHint(String? hint) {
    if (hint == null) return 0;
    final m = RegExp(r'(\d+)\s*(?:&nbsp;|\s)*files?', caseSensitive: false).firstMatch(hint);
    return m == null ? 0 : int.parse(m.group(1)!);
  }
}
