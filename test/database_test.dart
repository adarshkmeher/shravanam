import 'package:flutter_test/flutter_test.dart';
import 'package:shravanam/core/format.dart';
import 'package:shravanam/data/database.dart';
import 'package:shravanam/data/lecture_meta.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// These run against a real in-memory SQLite database, so the schema, the
/// upsert logic and the streak arithmetic are all exercised for real.
void main() {
  late Database db;
  late AppDatabase app;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 1, onCreate: AppDatabase.createSchema),
    );
    app = AppDatabase.forTesting(db);
  });

  tearDown(() async => db.close());

  const path = '/lectures/SP_SB_1-2-6_Bombay_1974-12-06_Title.mp3';

  group('progress', () {
    test('first tick creates a row and a session', () async {
      await app.recordProgress(
        path: path,
        kind: Kinds.sb,
        positionMs: 30000,
        durationMs: 1800000,
        deltaMs: 30000,
        newSession: true,
        completed: false,
      );
      final progress = await app.progressFor(path);
      expect(progress, isNotNull);
      expect(progress!.positionMs, 30000);
      expect(progress.sessions, 1);
      expect(progress.listenedMs, 30000);
      expect(progress.completed, isFalse);
      expect(progress.fraction, closeTo(0.0166, 0.001));
    });

    test('later ticks accumulate listened time but replace position', () async {
      for (var i = 1; i <= 3; i++) {
        await app.recordProgress(
          path: path,
          kind: Kinds.sb,
          positionMs: i * 10000,
          durationMs: 600000,
          deltaMs: 10000,
          newSession: i == 1,
          completed: false,
        );
      }
      final progress = await app.progressFor(path);
      expect(progress!.positionMs, 30000);
      expect(progress.listenedMs, 30000);
      expect(progress.sessions, 1);
    });

    test('re-hearing a lecture adds a session and more listened time', () async {
      await app.recordProgress(
        path: path,
        kind: Kinds.sb,
        positionMs: 600000,
        durationMs: 600000,
        deltaMs: 600000,
        newSession: true,
        completed: true,
      );
      await app.recordProgress(
        path: path,
        kind: Kinds.sb,
        positionMs: 60000,
        durationMs: 600000,
        deltaMs: 60000,
        newSession: true,
        completed: false,
      );
      final progress = await app.progressFor(path);
      expect(progress!.sessions, 2);
      expect(progress.listenedMs, 660000);
      // Completion is sticky: finishing once is not undone by a re-listen.
      expect(progress.completed, isTrue);
    });

    test('completing counts once in the daily tally', () async {
      final day = DateTime(2026, 3, 4, 9);
      for (var i = 0; i < 3; i++) {
        await app.recordProgress(
          path: path,
          kind: Kinds.sb,
          positionMs: 600000,
          durationMs: 600000,
          deltaMs: 1000,
          newSession: false,
          completed: true,
          now: day,
        );
      }
      final rows = await db.query('daily', where: 'day = ?', whereArgs: [dayKey(day)]);
      expect(rows.first['completed_count'], 1);
    });

    test('continue listening excludes finished and barely-started lectures',
        () async {
      await app.recordProgress(
        path: '/a.mp3',
        kind: Kinds.sb,
        positionMs: 300000,
        durationMs: 900000,
        deltaMs: 300000,
        newSession: true,
        completed: false,
      );
      await app.recordProgress(
        path: '/b.mp3',
        kind: Kinds.sb,
        positionMs: 900000,
        durationMs: 900000,
        deltaMs: 900000,
        newSession: true,
        completed: true,
      );
      await app.recordProgress(
        path: '/c.mp3',
        kind: Kinds.sb,
        positionMs: 2000,
        durationMs: 900000,
        deltaMs: 2000,
        newSession: true,
        completed: false,
      );
      final list = await app.continueListening();
      expect(list.map((p) => p.path), ['/a.mp3']);
    });

    test('progressForAll handles more paths than one SQL batch', () async {
      final paths = [for (var i = 0; i < 900; i++) '/lecture_$i.mp3'];
      for (final p in paths.take(5)) {
        await app.recordProgress(
          path: p,
          kind: Kinds.sb,
          positionMs: 1000,
          durationMs: 2000,
          deltaMs: 1000,
          newSession: true,
          completed: false,
        );
      }
      final map = await app.progressForAll(paths);
      expect(map.length, 5);
    });
  });

  group('statistics and streaks', () {
    Future<void> listenOn(DateTime day, int minutes) => app.recordProgress(
          path: '/l_${dayKey(day)}.mp3',
          kind: Kinds.sb,
          positionMs: minutes * 60000,
          durationMs: minutes * 60000,
          deltaMs: minutes * 60000,
          newSession: true,
          completed: false,
          now: day,
        );

    test('counts today, this week and all time', () async {
      final now = DateTime(2026, 3, 4, 10); // a Wednesday
      await listenOn(now, 20);
      await listenOn(now.subtract(const Duration(days: 1)), 30);
      await listenOn(now.subtract(const Duration(days: 40)), 45);

      final stats = await app.stats(goalMs: 15 * 60000, now: now);
      expect(stats.todayMs, 20 * 60000);
      expect(stats.weekMs, 50 * 60000);
      expect(stats.totalMs, 95 * 60000);
      expect(stats.last14Days.length, 14);
      expect(stats.last14Days.last.value, 20 * 60000);
    });

    test('a day counts only when the goal is reached', () async {
      final now = DateTime(2026, 3, 4, 10);
      await listenOn(now, 30);
      await listenOn(now.subtract(const Duration(days: 1)), 30);
      await listenOn(now.subtract(const Duration(days: 2)), 5); // short of goal
      await listenOn(now.subtract(const Duration(days: 3)), 30);

      final stats = await app.stats(goalMs: 30 * 60000, now: now);
      expect(stats.currentStreak, 2);
      expect(stats.longestStreak, 2);
    });

    test('today not yet heard does not break yesterday\'s run', () async {
      final now = DateTime(2026, 3, 4, 7);
      await listenOn(now.subtract(const Duration(days: 1)), 30);
      await listenOn(now.subtract(const Duration(days: 2)), 30);

      final stats = await app.stats(goalMs: 30 * 60000, now: now);
      expect(stats.currentStreak, 2);
    });

    test('a gap ends the run', () async {
      final now = DateTime(2026, 3, 4, 10);
      await listenOn(now, 30);
      await listenOn(now.subtract(const Duration(days: 2)), 30);
      await listenOn(now.subtract(const Duration(days: 3)), 30);

      final stats = await app.stats(goalMs: 30 * 60000, now: now);
      expect(stats.currentStreak, 1);
      expect(stats.longestStreak, 2);
    });

    test('tracks the most heard kinds', () async {
      final now = DateTime(2026, 3, 4, 10);
      await app.recordProgress(
        path: '/walk.mp3',
        kind: Kinds.walk,
        positionMs: 600000,
        durationMs: 600000,
        deltaMs: 600000,
        newSession: true,
        completed: false,
        now: now,
      );
      await listenOn(now, 30);
      final stats = await app.stats(goalMs: 0, now: now);
      expect(stats.topKinds.first.key, Kinds.sb);
      expect(stats.topKinds.map((e) => e.key), contains(Kinds.walk));
    });

    test('clearing history empties progress and statistics', () async {
      await listenOn(DateTime(2026, 3, 4, 10), 30);
      await app.clearHistory();
      final stats = await app.stats(goalMs: 0, now: DateTime(2026, 3, 4, 10));
      expect(stats.totalMs, 0);
      expect((await app.recentlyPlayed()).isEmpty, isTrue);
    });
  });

  group('favourites, playlists and bookmarks', () {
    test('toggling a favourite adds then removes it', () async {
      expect(await app.toggleFavorite(path), isTrue);
      expect((await app.favorites()).contains(path), isTrue);
      expect(await app.toggleFavorite(path), isFalse);
      expect((await app.favorites()).isEmpty, isTrue);
    });

    test('playlist items keep their order and can be reordered', () async {
      final id = await app.createPlaylist('Morning hearing');
      await app.addToPlaylist(id, '/a.mp3');
      await app.addToPlaylist(id, '/b.mp3');
      await app.addToPlaylist(id, '/c.mp3');
      expect(await app.playlistItems(id), ['/a.mp3', '/b.mp3', '/c.mp3']);

      await app.reorderPlaylist(id, ['/c.mp3', '/a.mp3', '/b.mp3']);
      expect(await app.playlistItems(id), ['/c.mp3', '/a.mp3', '/b.mp3']);
    });

    test('adding the same lecture twice does not duplicate it', () async {
      final id = await app.createPlaylist('Commute');
      await app.addToPlaylist(id, '/a.mp3');
      await app.addToPlaylist(id, '/a.mp3');
      expect((await app.playlistItems(id)).length, 1);
    });

    test('deleting a playlist removes its items', () async {
      final id = await app.createPlaylist('Temp');
      await app.addToPlaylist(id, '/a.mp3');
      await app.deletePlaylist(id);
      final rows = await db.query('playlist_items');
      expect(rows, isEmpty);
    });

    test('bookmarks for one lecture are ordered by position', () async {
      await app.addBookmark(path, 90000, 'later');
      await app.addBookmark(path, 30000, 'earlier');
      final marks = await app.bookmarks(path: path);
      expect(marks.map((b) => b.note), ['earlier', 'later']);

      await app.updateBookmarkNote(marks.first.id, 'edited');
      expect((await app.bookmarks(path: path)).first.note, 'edited');

      await app.deleteBookmark(marks.first.id);
      expect((await app.bookmarks(path: path)).length, 1);
    });
  });

  group('catalog cache', () {
    test('replacing the catalog swaps every row atomically', () async {
      await app.replaceCatalog(
        lectures: [
          for (var i = 0; i < 700; i++)
            {'path': '/x_$i.mp3', 'folder': '/x', 'size_bytes': i},
        ],
        folders: [
          {'path': '/x', 'parent': null, 'name': 'X', 'file_count': 700,
            'total_count': 700, 'position': 0},
        ],
      );
      expect(await app.lectureCount(), 700);

      await app.replaceCatalog(
        lectures: [{'path': '/y.mp3', 'folder': '/y', 'size_bytes': 1}],
        folders: [
          {'path': '/y', 'parent': null, 'name': 'Y', 'file_count': 1,
            'total_count': 1, 'position': 0},
        ],
      );
      expect(await app.lectureCount(), 1);
      expect((await app.allFolderRows()).single['name'], 'Y');
    });
  });
}
