import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/format.dart';
import 'models.dart';

/// Local persistence. Everything the user creates lives here; nothing needs an
/// account. Tables are deliberately flat so a sync layer can be added later
/// without reshaping the data.
class AppDatabase {
  AppDatabase._(this._db);

  final Database _db;
  static AppDatabase? _instance;

  static Future<AppDatabase> open() async {
    if (_instance != null) return _instance!;
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'shravanam.db'),
      version: 1,
      onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
      onCreate: createSchema,
    );
    return _instance = AppDatabase._(db);
  }

  /// Exposed so tests can build the same schema on an in-memory database.
  static Future<void> createSchema(Database db, int version) async {
    final b = db.batch();
    b.execute('''
      CREATE TABLE progress(
        path TEXT PRIMARY KEY,
        position_ms INTEGER NOT NULL DEFAULT 0,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        completed INTEGER NOT NULL DEFAULT 0,
        sessions INTEGER NOT NULL DEFAULT 0,
        listened_ms INTEGER NOT NULL DEFAULT 0,
        last_played_at INTEGER NOT NULL DEFAULT 0,
        first_played_at INTEGER NOT NULL DEFAULT 0
      )''');
    b.execute('CREATE INDEX idx_progress_last ON progress(last_played_at DESC)');
    b.execute('''
      CREATE TABLE daily(
        day TEXT PRIMARY KEY,
        listened_ms INTEGER NOT NULL DEFAULT 0,
        completed_count INTEGER NOT NULL DEFAULT 0
      )''');
    b.execute('''
      CREATE TABLE daily_kind(
        day TEXT NOT NULL,
        kind TEXT NOT NULL,
        listened_ms INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY(day, kind)
      )''');
    b.execute('''
      CREATE TABLE favorites(
        path TEXT PRIMARY KEY,
        added_at INTEGER NOT NULL
      )''');
    b.execute('''
      CREATE TABLE downloads(
        path TEXT PRIMARY KEY,
        state TEXT NOT NULL,
        received_bytes INTEGER NOT NULL DEFAULT 0,
        total_bytes INTEGER NOT NULL DEFAULT 0,
        file_path TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        error TEXT
      )''');
    b.execute('''
      CREATE TABLE bookmarks(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        path TEXT NOT NULL,
        position_ms INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL
      )''');
    b.execute('CREATE INDEX idx_bookmarks_path ON bookmarks(path)');
    b.execute('''
      CREATE TABLE playlists(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )''');
    b.execute('''
      CREATE TABLE playlist_items(
        playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
        path TEXT NOT NULL,
        position INTEGER NOT NULL,
        PRIMARY KEY(playlist_id, path)
      )''');
    // Cached catalog: one row per lecture, refreshed from the source index.
    b.execute('''
      CREATE TABLE lectures(
        path TEXT PRIMARY KEY,
        folder TEXT NOT NULL,
        size_bytes INTEGER NOT NULL DEFAULT 0
      )''');
    b.execute('CREATE INDEX idx_lectures_folder ON lectures(folder)');
    b.execute('''
      CREATE TABLE folders(
        path TEXT PRIMARY KEY,
        parent TEXT,
        name TEXT NOT NULL,
        file_count INTEGER NOT NULL DEFAULT 0,
        total_count INTEGER NOT NULL DEFAULT 0,
        position INTEGER NOT NULL DEFAULT 0
      )''');
    b.execute('CREATE INDEX idx_folders_parent ON folders(parent)');
    await b.commit(noResult: true);
  }

  Database get raw => _db;

  /// Wraps an already-open database. Used by tests.
  @visibleForTesting
  factory AppDatabase.forTesting(Database db) = AppDatabase._;

  // -------------------------------------------------------------------------
  // Catalog cache
  // -------------------------------------------------------------------------

  Future<int> lectureCount() async =>
      Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM lectures')) ?? 0;

  Future<void> replaceCatalog({
    required List<Map<String, Object?>> lectures,
    required List<Map<String, Object?>> folders,
  }) async {
    await _db.transaction((txn) async {
      await txn.delete('lectures');
      await txn.delete('folders');
      const chunk = 400;
      for (var i = 0; i < lectures.length; i += chunk) {
        final b = txn.batch();
        for (final row in lectures.skip(i).take(chunk)) {
          b.insert('lectures', row, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await b.commit(noResult: true);
      }
      for (var i = 0; i < folders.length; i += chunk) {
        final b = txn.batch();
        for (final row in folders.skip(i).take(chunk)) {
          b.insert('folders', row, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await b.commit(noResult: true);
      }
    });
  }

  Future<List<Map<String, Object?>>> allLectureRows() =>
      _db.query('lectures', columns: ['path', 'folder', 'size_bytes']);

  Future<List<Map<String, Object?>>> allFolderRows() =>
      _db.query('folders', orderBy: 'position ASC');

  // -------------------------------------------------------------------------
  // Progress and statistics
  // -------------------------------------------------------------------------

  Future<Progress?> progressFor(String path) async {
    final rows = await _db.query('progress', where: 'path = ?', whereArgs: [path], limit: 1);
    return rows.isEmpty ? null : Progress.fromMap(rows.first);
  }

  Future<Map<String, Progress>> progressForAll(List<String> paths) async {
    if (paths.isEmpty) return {};
    final out = <String, Progress>{};
    const chunk = 400;
    for (var i = 0; i < paths.length; i += chunk) {
      final slice = paths.skip(i).take(chunk).toList();
      final marks = List.filled(slice.length, '?').join(',');
      final rows = await _db.query('progress', where: 'path IN ($marks)', whereArgs: slice);
      for (final r in rows) {
        final pr = Progress.fromMap(r);
        out[pr.path] = pr;
      }
    }
    return out;
  }

  /// Records a playback tick. [deltaMs] is time actually listened since the
  /// last tick; it drives all statistics, so seeking never inflates totals.
  Future<void> recordProgress({
    required String path,
    required String kind,
    required int positionMs,
    required int durationMs,
    required int deltaMs,
    required bool newSession,
    required bool completed,
    DateTime? now,
  }) async {
    final t = now ?? DateTime.now();
    final nowMs = t.millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      final existing =
          await txn.query('progress', where: 'path = ?', whereArgs: [path], limit: 1);
      final wasCompleted =
          existing.isNotEmpty && ((existing.first['completed'] as int?) ?? 0) == 1;
      if (existing.isEmpty) {
        await txn.insert('progress', {
          'path': path,
          'position_ms': positionMs,
          'duration_ms': durationMs,
          'completed': completed ? 1 : 0,
          'sessions': 1,
          'listened_ms': deltaMs,
          'last_played_at': nowMs,
          'first_played_at': nowMs,
        });
      } else {
        await txn.rawUpdate(
          '''UPDATE progress SET
               position_ms = ?,
               duration_ms = CASE WHEN ? > 0 THEN ? ELSE duration_ms END,
               completed = CASE WHEN ? = 1 THEN 1 ELSE completed END,
               sessions = sessions + ?,
               listened_ms = listened_ms + ?,
               last_played_at = ?
             WHERE path = ?''',
          [
            positionMs,
            durationMs,
            durationMs,
            completed ? 1 : 0,
            newSession ? 1 : 0,
            deltaMs,
            nowMs,
            path,
          ],
        );
      }
      if (deltaMs > 0 || (completed && !wasCompleted)) {
        final day = dayKey(t);
        final inc = completed && !wasCompleted ? 1 : 0;
        await txn.rawInsert(
          '''INSERT INTO daily(day, listened_ms, completed_count) VALUES(?, ?, ?)
             ON CONFLICT(day) DO UPDATE SET
               listened_ms = listened_ms + excluded.listened_ms,
               completed_count = completed_count + excluded.completed_count''',
          [day, deltaMs, inc],
        );
        if (deltaMs > 0) {
          await txn.rawInsert(
            '''INSERT INTO daily_kind(day, kind, listened_ms) VALUES(?, ?, ?)
               ON CONFLICT(day, kind) DO UPDATE SET
                 listened_ms = listened_ms + excluded.listened_ms''',
            [day, kind, deltaMs],
          );
        }
      }
    });
  }

  Future<void> markCompleted(String path, bool completed) async {
    await _db.update('progress', {'completed': completed ? 1 : 0},
        where: 'path = ?', whereArgs: [path]);
  }

  Future<void> clearProgress(String path) =>
      _db.delete('progress', where: 'path = ?', whereArgs: [path]);

  Future<List<Progress>> recentlyPlayed({int limit = 30}) async {
    final rows = await _db.query('progress',
        orderBy: 'last_played_at DESC', limit: limit, where: 'last_played_at > 0');
    return rows.map(Progress.fromMap).toList();
  }

  Future<List<Progress>> continueListening({int limit = 12}) async {
    final rows = await _db.query(
      'progress',
      where: 'completed = 0 AND position_ms > 5000 AND last_played_at > 0',
      orderBy: 'last_played_at DESC',
      limit: limit,
    );
    return rows.map(Progress.fromMap).toList();
  }

  Future<List<Progress>> completedLectures({int limit = 200}) async {
    final rows = await _db.query('progress',
        where: 'completed = 1', orderBy: 'last_played_at DESC', limit: limit);
    return rows.map(Progress.fromMap).toList();
  }

  Future<int> listenedOn(DateTime day) async {
    final rows = await _db
        .query('daily', columns: ['listened_ms'], where: 'day = ?', whereArgs: [dayKey(day)]);
    return rows.isEmpty ? 0 : (rows.first['listened_ms'] as int?) ?? 0;
  }

  Future<Map<String, int>> dailyTotals() async {
    final rows = await _db.query('daily', columns: ['day', 'listened_ms']);
    return {
      for (final r in rows) r['day'] as String: (r['listened_ms'] as int?) ?? 0,
    };
  }

  /// [goalMs] defines which days count towards a streak.
  Future<Stats> stats({required int goalMs, DateTime? now}) async {
    final t = now ?? DateTime.now();
    final totals = await dailyTotals();
    final today = dateOnly(t);

    int sumSince(DateTime from) {
      var total = 0;
      totals.forEach((k, v) {
        final d = parseDayKey(k);
        if (!d.isBefore(from) && !d.isAfter(today)) total += v;
      });
      return total;
    }

    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    final monthStart = DateTime(t.year, t.month, 1);
    final totalMs = totals.values.fold<int>(0, (a, b) => a + b);

    final threshold = goalMs <= 0 ? 60000 : goalMs;
    bool hit(DateTime d) => (totals[dayKey(d)] ?? 0) >= threshold;

    var current = 0;
    var cursor = today;
    if (!hit(cursor)) cursor = cursor.subtract(const Duration(days: 1));
    while (hit(cursor)) {
      current++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    var longest = 0;
    final days = totals.keys.map(parseDayKey).toList()..sort();
    DateTime? prev;
    var run = 0;
    for (final d in days) {
      if (!hit(d)) {
        run = 0;
        prev = d;
        continue;
      }
      if (prev != null && d.difference(prev).inDays == 1 && hit(prev)) {
        run++;
      } else {
        run = 1;
      }
      if (run > longest) longest = run;
      prev = d;
    }

    final last14 = <MapEntry<DateTime, int>>[];
    for (var i = 13; i >= 0; i--) {
      final d = today.subtract(Duration(days: i));
      last14.add(MapEntry(d, totals[dayKey(d)] ?? 0));
    }

    final kindRows = await _db.rawQuery(
        'SELECT kind, SUM(listened_ms) AS ms FROM daily_kind GROUP BY kind ORDER BY ms DESC LIMIT 6');
    final counts = await _db.rawQuery(
        'SELECT SUM(completed) AS c, COUNT(*) AS n FROM progress WHERE last_played_at > 0');

    return Stats(
      todayMs: totals[dayKey(today)] ?? 0,
      weekMs: sumSince(weekStart),
      monthMs: sumSince(monthStart),
      totalMs: totalMs,
      completedCount: (counts.first['c'] as int?) ?? 0,
      startedCount: (counts.first['n'] as int?) ?? 0,
      currentStreak: current,
      longestStreak: longest < current ? current : longest,
      last14Days: last14,
      topKinds: [
        for (final r in kindRows)
          MapEntry(r['kind'] as String, (r['ms'] as int?) ?? 0),
      ],
    );
  }

  Future<void> clearHistory() async {
    await _db.transaction((txn) async {
      await txn.delete('progress');
      await txn.delete('daily');
      await txn.delete('daily_kind');
    });
  }

  // -------------------------------------------------------------------------
  // Favorites
  // -------------------------------------------------------------------------

  Future<Set<String>> favorites() async {
    final rows = await _db.query('favorites', columns: ['path'], orderBy: 'added_at DESC');
    return {for (final r in rows) r['path'] as String};
  }

  Future<List<String>> favoritesOrdered() async {
    final rows = await _db.query('favorites', columns: ['path'], orderBy: 'added_at DESC');
    return [for (final r in rows) r['path'] as String];
  }

  Future<bool> toggleFavorite(String path) async {
    final rows = await _db.query('favorites', where: 'path = ?', whereArgs: [path], limit: 1);
    if (rows.isEmpty) {
      await _db.insert('favorites', {
        'path': path,
        'added_at': DateTime.now().millisecondsSinceEpoch,
      });
      return true;
    }
    await _db.delete('favorites', where: 'path = ?', whereArgs: [path]);
    return false;
  }

  // -------------------------------------------------------------------------
  // Downloads
  // -------------------------------------------------------------------------

  Future<Map<String, DownloadRecord>> downloads() async {
    final rows = await _db.query('downloads', orderBy: 'updated_at DESC');
    return {
      for (final r in rows) r['path'] as String: DownloadRecord.fromMap(r),
    };
  }

  Future<void> putDownload(DownloadRecord record) => _db.insert(
        'downloads',
        record.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<void> deleteDownload(String path) =>
      _db.delete('downloads', where: 'path = ?', whereArgs: [path]);

  // -------------------------------------------------------------------------
  // Bookmarks
  // -------------------------------------------------------------------------

  Future<int> addBookmark(String path, int positionMs, String note) => _db.insert('bookmarks', {
        'path': path,
        'position_ms': positionMs,
        'note': note,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

  Future<void> updateBookmarkNote(int id, String note) =>
      _db.update('bookmarks', {'note': note}, where: 'id = ?', whereArgs: [id]);

  Future<void> deleteBookmark(int id) =>
      _db.delete('bookmarks', where: 'id = ?', whereArgs: [id]);

  Future<List<Bookmark>> bookmarks({String? path}) async {
    final rows = await _db.query(
      'bookmarks',
      where: path == null ? null : 'path = ?',
      whereArgs: path == null ? null : [path],
      orderBy: path == null ? 'created_at DESC' : 'position_ms ASC',
    );
    return [
      for (final r in rows)
        Bookmark(
          id: r['id'] as int,
          path: r['path'] as String,
          positionMs: r['position_ms'] as int,
          note: (r['note'] as String?) ?? '',
          createdAt: r['created_at'] as int,
        ),
    ];
  }

  // -------------------------------------------------------------------------
  // Playlists
  // -------------------------------------------------------------------------

  Future<List<Playlist>> playlists() async {
    final rows = await _db.rawQuery('''
      SELECT p.id, p.name, p.created_at,
             (SELECT COUNT(*) FROM playlist_items i WHERE i.playlist_id = p.id) AS n
      FROM playlists p ORDER BY p.created_at DESC''');
    return [
      for (final r in rows)
        Playlist(
          id: r['id'] as int,
          name: r['name'] as String,
          createdAt: r['created_at'] as int,
          itemCount: (r['n'] as int?) ?? 0,
        ),
    ];
  }

  Future<int> createPlaylist(String name) => _db.insert('playlists', {
        'name': name,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });

  Future<void> renamePlaylist(int id, String name) =>
      _db.update('playlists', {'name': name}, where: 'id = ?', whereArgs: [id]);

  /// Deletes a playlist and its items. Items are removed explicitly rather
  /// than relying on the foreign-key pragma being enabled.
  Future<void> deletePlaylist(int id) async {
    await _db.transaction((txn) async {
      await txn.delete('playlist_items', where: 'playlist_id = ?', whereArgs: [id]);
      await txn.delete('playlists', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> addToPlaylist(int id, String path) async {
    final maxPos = Sqflite.firstIntValue(await _db.rawQuery(
          'SELECT MAX(position) FROM playlist_items WHERE playlist_id = ?',
          [id],
        )) ??
        0;
    await _db.insert(
      'playlist_items',
      {'playlist_id': id, 'path': path, 'position': maxPos + 1},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<void> removeFromPlaylist(int id, String path) => _db.delete('playlist_items',
      where: 'playlist_id = ? AND path = ?', whereArgs: [id, path]);

  Future<List<String>> playlistItems(int id) async {
    final rows = await _db.query('playlist_items',
        columns: ['path'], where: 'playlist_id = ?', whereArgs: [id], orderBy: 'position ASC');
    return [for (final r in rows) r['path'] as String];
  }

  Future<void> reorderPlaylist(int id, List<String> paths) async {
    await _db.transaction((txn) async {
      final b = txn.batch();
      for (var i = 0; i < paths.length; i++) {
        b.update('playlist_items', {'position': i + 1},
            where: 'playlist_id = ? AND path = ?', whereArgs: [id, paths[i]]);
      }
      await b.commit(noResult: true);
    });
  }
}
