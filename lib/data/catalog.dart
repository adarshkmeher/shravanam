import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../core/format.dart';
import 'database.dart';
import 'lecture_meta.dart';
import 'models.dart';
import 'source_client.dart';

/// Version of the bundled seed index. Bumping it re-seeds the cache on upgrade.
const kSeedCatalogVersion = 1;

enum CatalogStatus { idle, loading, refreshing, ready, error }

/// Owns the lecture index: the browse tree, the search index and metadata.
///
/// Startup order is chosen so the UI is usable immediately and never blocks on
/// the network:
///   1. Read the cached index from SQLite (typically a few hundred ms).
///   2. If empty, load the seed index bundled in the APK (metadata only).
///   3. Optionally refresh from the source site in the background.
class CatalogRepository extends ChangeNotifier {
  CatalogRepository({required this.db, SourceClient? client})
      : _client = client ?? SourceClient();

  final AppDatabase db;
  final SourceClient _client;

  final Map<String, Lecture> _byPath = {};
  final Map<String, FolderNode> _folders = {};
  List<Lecture> _all = const [];

  CatalogStatus status = CatalogStatus.idle;
  String? errorMessage;
  int refreshDone = 0;
  int refreshQueued = 0;
  bool _refreshing = false;
  bool _cancelRefresh = false;

  int get lectureCount => _all.length;
  List<Lecture> get all => _all;
  Lecture? lecture(String path) => _byPath[path];
  FolderNode? folder(String path) => _folders[path];
  bool get isEmpty => _all.isEmpty;

  List<Lecture> lecturesIn(String folderPath) {
    final out = [
      for (final l in _all)
        if (l.folder == folderPath) l,
    ];
    out.sort(_compare);
    return out;
  }

  /// Every lecture at or below [folderPath], used for "play all".
  List<Lecture> lecturesUnder(String folderPath) {
    final out = [
      for (final l in _all)
        if (l.folder == folderPath || l.folder.startsWith('$folderPath/')) l,
    ];
    out.sort(_compare);
    return out;
  }

  List<FolderNode> childrenOf(String folderPath) {
    final node = _folders[folderPath];
    if (node == null) return const [];
    return [
      for (final c in node.childFolders)
        if (_folders[c] != null) _folders[c]!,
    ];
  }

  static int _compare(Lecture a, Lecture b) {
    final ra = a.meta.ref, rb = b.meta.ref;
    if (ra != null && rb != null && ra != rb) {
      final c = _compareRef(ra, rb);
      if (c != 0) return c;
    }
    final da = a.meta.date, dbb = b.meta.date;
    if (da != null && dbb != null && da != dbb) return da.compareTo(dbb);
    return a.fileName.toLowerCase().compareTo(b.fileName.toLowerCase());
  }

  static int _compareRef(String a, String b) {
    final na = RegExp(r'\d+').allMatches(a).map((m) => int.parse(m.group(0)!)).toList();
    final nb = RegExp(r'\d+').allMatches(b).map((m) => int.parse(m.group(0)!)).toList();
    for (var i = 0; i < na.length && i < nb.length; i++) {
      if (na[i] != nb[i]) return na[i].compareTo(nb[i]);
    }
    return na.length.compareTo(nb.length);
  }

  // -------------------------------------------------------------------------
  // Loading
  // -------------------------------------------------------------------------

  Future<void> load() async {
    status = CatalogStatus.loading;
    notifyListeners();
    try {
      final rows = await db.allLectureRows();
      if (rows.isNotEmpty) {
        _ingestRows(rows, await db.allFolderRows());
      } else {
        await _loadSeed();
      }
      status = CatalogStatus.ready;
    } catch (e) {
      errorMessage = '$e';
      status = CatalogStatus.error;
      // A broken cache must never leave the app empty.
      if (_all.isEmpty) {
        try {
          await _loadSeed();
          status = CatalogStatus.ready;
        } catch (_) {}
      }
    }
    notifyListeners();
  }

  Future<void> _loadSeed() async {
    final text = await rootBundle.loadString('assets/catalog.json');
    final data = json.decode(text) as Map<String, Object?>;
    final lectures = <Map<String, Object?>>[];
    final folders = <Map<String, Object?>>[];
    final fileEntries = (data['files'] as List).cast<List<Object?>>();
    for (final e in fileEntries) {
      lectures.add({
        'path': e[0] as String,
        'folder': (e[0] as String).substring(0, (e[0] as String).lastIndexOf('/')),
        'size_bytes': (e[1] as num).toInt(),
      });
    }
    final folderEntries = (data['folders'] as List).cast<List<Object?>>();
    for (var i = 0; i < folderEntries.length; i++) {
      final e = folderEntries[i];
      folders.add({
        'path': e[0] as String,
        'parent': e[1] as String?,
        'name': e[2] as String,
        'file_count': (e[3] as num).toInt(),
        'total_count': (e[4] as num).toInt(),
        'position': i,
      });
    }
    _ingestRows(lectures, folders);
    unawaited(db.replaceCatalog(lectures: lectures, folders: folders));
  }

  void _ingestRows(
    List<Map<String, Object?>> lectureRows,
    List<Map<String, Object?>> folderRows,
  ) {
    _byPath.clear();
    _folders.clear();
    final list = <Lecture>[];
    for (final r in lectureRows) {
      final l = Lecture.fromPath(
        path: r['path'] as String,
        sizeBytes: (r['size_bytes'] as int?) ?? 0,
      );
      list.add(l);
      _byPath[l.path] = l;
    }
    list.sort(_compare);
    _all = List.unmodifiable(list);

    final childMap = <String, List<String>>{};
    for (final r in folderRows) {
      final parent = r['parent'] as String?;
      if (parent != null) childMap.putIfAbsent(parent, () => []).add(r['path'] as String);
    }
    for (final r in folderRows) {
      final path = r['path'] as String;
      _folders[path] = FolderNode(
        path: path,
        name: r['name'] as String,
        childFolders: childMap[path] ?? const [],
        fileCount: (r['file_count'] as int?) ?? 0,
        totalFileCount: (r['total_count'] as int?) ?? 0,
      );
    }
    _searchIndex = null;
  }

  // -------------------------------------------------------------------------
  // Refresh from source
  // -------------------------------------------------------------------------

  bool get isRefreshing => _refreshing;

  void cancelRefresh() => _cancelRefresh = true;

  /// Re-crawls the source index. Metadata only: a few hundred small pages,
  /// fetched one at a time with a delay between them. Existing data stays in
  /// place until the crawl completes, so a failure is never destructive.
  Future<bool> refreshFromSource() async {
    if (_refreshing) return false;
    _refreshing = true;
    _cancelRefresh = false;
    refreshDone = 0;
    refreshQueued = 1;
    errorMessage = null;
    status = CatalogStatus.refreshing;
    notifyListeners();

    final lectureRows = <Map<String, Object?>>[];
    final folderRows = <Map<String, Object?>>[];
    final fileCounts = <String, int>{};
    final parentOf = <String, String?>{};
    final names = <String, String>{};
    final order = <String>[];

    try {
      await _client.crawl(
        Source.root,
        shouldStop: () => _cancelRefresh,
        onProgress: (done, queued) {
          refreshDone = done;
          refreshQueued = queued;
          notifyListeners();
        },
        onPage: (page) {
          if (!names.containsKey(page.path)) {
            names[page.path] = folderDisplayName(page.path.split('/').last);
            parentOf[page.path] = page.path == Source.root
                ? null
                : page.path.substring(0, page.path.lastIndexOf('/'));
            order.add(page.path);
          }
          for (final f in page.folders) {
            names[f.$1] = folderDisplayName(f.$2);
            parentOf[f.$1] = page.path;
            if (!order.contains(f.$1)) order.add(f.$1);
          }
          fileCounts[page.path] = page.files.length;
          for (final f in page.files) {
            lectureRows.add({
              'path': f.$1,
              'folder': page.path,
              'size_bytes': f.$2,
            });
          }
        },
      );
      if (_cancelRefresh) {
        _refreshing = false;
        status = CatalogStatus.ready;
        notifyListeners();
        return false;
      }
      if (lectureRows.isEmpty) throw SourceException('No lectures found at the source.');

      int totalUnder(String path) {
        var total = fileCounts[path] ?? 0;
        for (final e in parentOf.entries) {
          if (e.value == path) total += totalUnder(e.key);
        }
        return total;
      }

      for (var i = 0; i < order.length; i++) {
        final path = order[i];
        folderRows.add({
          'path': path,
          'parent': parentOf[path],
          'name': names[path] ?? prettifySegment(path.split('/').last),
          'file_count': fileCounts[path] ?? 0,
          'total_count': totalUnder(path),
          'position': i,
        });
      }

      await db.replaceCatalog(lectures: lectureRows, folders: folderRows);
      _ingestRows(lectureRows, folderRows);
      status = CatalogStatus.ready;
      _refreshing = false;
      notifyListeners();
      return true;
    } catch (e) {
      errorMessage = e is SourceException ? e.message : 'Refresh failed: $e';
      status = _all.isEmpty ? CatalogStatus.error : CatalogStatus.ready;
      _refreshing = false;
      notifyListeners();
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // Search
  // -------------------------------------------------------------------------

  List<_IndexEntry>? _searchIndex;

  List<_IndexEntry> get _index =>
      _searchIndex ??= [for (final l in _all) _IndexEntry(l, l.searchBlob)];

  /// Token-AND search over title, place, date, scripture reference and topic.
  /// Results are ranked: exact-ish title hits first, then reference/place hits.
  List<Lecture> search(String query, {int limit = 120}) {
    final q = normalizeForSearch(query);
    if (q.isEmpty) return const [];
    final tokens = q.split(' ').where((t) => t.isNotEmpty).toList();
    final scored = <(int, Lecture)>[];
    for (final entry in _index) {
      var score = 0;
      var matchedAll = true;
      for (final t in tokens) {
        final idx = entry.blob.indexOf(t);
        if (idx < 0) {
          matchedAll = false;
          break;
        }
        score += idx == 0 ? 6 : (entry.blob.contains(' $t') ? 4 : 1);
        if (RegExp('(^| )$t( |\$)').hasMatch(entry.blob)) score += 3;
      }
      if (!matchedAll) continue;
      if (entry.lecture.meta.title != null) score += 2;
      scored.add((score, entry.lecture));
    }
    scored.sort((a, b) {
      final c = b.$1.compareTo(a.$1);
      if (c != 0) return c;
      return _compare(a.$2, b.$2);
    });
    return [for (final s in scored.take(limit)) s.$2];
  }

  /// Suggestions shown on an empty search box.
  List<String> get searchSuggestions => const [
        'Bhagavad Gita',
        'Bombay 1974',
        'Morning Walk',
        'Chanting',
        'Krishna',
        'Mayapur',
        'Nectar of Devotion',
        'Vrindavan 1976',
      ];

  // -------------------------------------------------------------------------
  // Recommendations ("Hear today")
  // -------------------------------------------------------------------------

  /// Simple, transparent picks: a lecture recorded on today's calendar day,
  /// then something from the kind heard most recently, then a short lecture.
  /// No opaque scoring, no network calls.
  List<({String reason, Lecture lecture})> suggestions({
    required DateTime today,
    required Set<String> exclude,
    String? affinityKind,
    int count = 3,
  }) {
    final out = <({String reason, Lecture lecture})>[];
    final used = <String>{...exclude};

    Lecture? pick(bool Function(Lecture) test, int seed) {
      final pool = [
        for (final l in _all)
          if (!used.contains(l.path) && test(l)) l,
      ];
      if (pool.isEmpty) return null;
      final l = pool[seed.abs() % pool.length];
      used.add(l.path);
      return l;
    }

    final mmdd = '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';
    final seed = today.year * 366 + today.month * 31 + today.day;

    final onThisDay = pick((l) => l.meta.date?.endsWith(mmdd) ?? false, seed);
    if (onThisDay != null) {
      out.add((
        reason: 'Spoken on this day in ${onThisDay.meta.year}',
        lecture: onThisDay,
      ));
    }
    if (affinityKind != null && out.length < count) {
      final same = pick((l) => l.meta.kind == affinityKind, seed + 7);
      if (same != null) {
        out.add((reason: 'More ${same.meta.kind}', lecture: same));
      }
    }
    while (out.length < count) {
      final short = pick(
        (l) => l.sizeBytes > 0 && l.estimatedDuration.inMinutes <= 35,
        seed + out.length * 31 + 3,
      );
      if (short == null) break;
      out.add((reason: 'A short hearing', lecture: short));
    }
    return out;
  }

  /// Lectures recorded on this calendar day in any year.
  List<Lecture> onThisDay(DateTime day) {
    final mmdd = '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    final out = [
      for (final l in _all)
        if (l.meta.date?.endsWith(mmdd) ?? false) l,
    ];
    out.sort((a, b) => (a.meta.date ?? '').compareTo(b.meta.date ?? ''));
    return out;
  }

  String describeCoverage() {
    final years = <int>{};
    for (final l in _all) {
      final y = l.meta.year;
      if (y != null) years.add(y);
    }
    if (years.isEmpty) return '$lectureCount lectures';
    final sorted = years.toList()..sort();
    return '$lectureCount lectures · ${sorted.first}–${sorted.last}';
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }
}

class _IndexEntry {
  _IndexEntry(this.lecture, this.blob);
  final Lecture lecture;
  final String blob;
}

/// Formats "synced 2 hours ago" style text for the settings screen.
String describeSync(int epochMs) {
  if (epochMs <= 0) return 'Using the index bundled with the app';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(epochMs));
  if (d.inMinutes < 2) return 'Updated just now';
  if (d.inHours < 1) return 'Updated ${d.inMinutes} minutes ago';
  if (d.inHours < 24) return 'Updated ${d.inHours} hours ago';
  return 'Updated ${fmtRelative(epochMs).toLowerCase()}';
}
