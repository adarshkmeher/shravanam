import 'dart:async';

import 'package:flutter/foundation.dart';

import '../audio/audio_handler.dart';
import '../core/format.dart';
import 'catalog.dart';
import 'database.dart';
import 'download_manager.dart';
import 'models.dart';
import 'settings.dart';

/// Application state and the single place where playback, tracking and the
/// library meet.
///
/// Progress is written on a timer while playing and on every transport event,
/// so the exact position survives the app being swiped away or killed.
class AppController extends ChangeNotifier {
  AppController({
    required this.db,
    required this.catalog,
    required this.settings,
    required this.downloads,
    required this.handler,
  });

  final AppDatabase db;
  final CatalogRepository catalog;
  final SettingsStore settings;
  final DownloadManager downloads;
  final LectureAudioHandler handler;

  final ValueNotifier<String?> snack = ValueNotifier(null);

  Set<String> _favorites = {};
  List<Progress> _continueList = [];
  List<Progress> _recent = [];
  Stats _stats = Stats.empty;
  Lecture? _current;
  Progress? _currentProgress;

  Timer? _ticker;
  Duration _lastTickPosition = Duration.zero;
  int _lastPersist = 0;
  bool _sessionCounted = false;

  Lecture? get current => _current;
  Progress? get currentProgress => _currentProgress;
  Stats get stats => _stats;
  Set<String> get favorites => _favorites;
  List<Progress> get continueList => _continueList;
  List<Progress> get recent => _recent;

  bool isFavorite(String path) => _favorites.contains(path);

  // -------------------------------------------------------------------------
  // Lifecycle
  // -------------------------------------------------------------------------

  Future<void> init() async {
    handler.setSkipDurations(
      forward: settings.skipForward,
      back: settings.skipBack,
    );
    settings.addListener(() {
      handler.setSkipDurations(
        forward: settings.skipForward,
        back: settings.skipBack,
      );
    });

    _favorites = await db.favorites();
    await refreshLibraryState();

    handler.completedController.stream.listen(_onCompleted);
    handler.errorController.stream.listen((message) => snack.value = message);

    handler.playbackState.listen((state) {
      if (state.playing) {
        _startTicker();
      } else {
        _stopTicker();
        unawaited(_persist(force: true));
      }
      notifyListeners();
    });

    handler.mediaItem.listen((item) {
      final path = item?.extras?[MediaKeys.path] as String?;
      if (path == null) return;
      if (_current?.path != path) {
        _current = catalog.lecture(path);
        _sessionCounted = false;
        _lastTickPosition = Duration.zero;
        unawaited(settings.setLastPlayedPath(path));
        unawaited(_loadCurrentProgress());
      }
      notifyListeners();
    });

    // Restore the last lecture (paused) so "Continue" is instant on reopen.
    final lastPath = settings.lastPlayedPath;
    if (lastPath != null) {
      final lecture = catalog.lecture(lastPath);
      final progress = await db.progressFor(lastPath);
      if (lecture != null && progress != null && !progress.completed) {
        await _prepare(
          [lecture],
          index: 0,
          startAt: Duration(milliseconds: progress.positionMs),
          autoPlay: false,
        );
      }
    }
  }

  Future<void> refreshLibraryState() async {
    _continueList = await db.continueListening();
    _recent = await db.recentlyPlayed();
    _stats = await db.stats(goalMs: settings.streakEnabled ? settings.goalMs : 60000);
    notifyListeners();
  }

  Future<void> _loadCurrentProgress() async {
    final path = _current?.path;
    if (path == null) return;
    _currentProgress = await db.progressFor(path);
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Playback
  // -------------------------------------------------------------------------

  Future<PlayRequest> _toRequest(Lecture lecture) async {
    final file = downloads.fileFor(lecture.path);
    return PlayRequest(
      lecture: lecture,
      uri: file != null ? Uri.file(file.path) : lecture.streamUri,
      offline: file != null,
    );
  }

  Future<void> _prepare(
    List<Lecture> lectures, {
    required int index,
    Duration startAt = Duration.zero,
    bool autoPlay = true,
  }) async {
    final requests = <PlayRequest>[];
    for (final l in lectures) {
      requests.add(await _toRequest(l));
    }
    await handler.setQueueAndPlay(
      requests,
      startIndex: index,
      startPosition: startAt,
      speed: settings.speed,
      autoPlay: autoPlay,
    );
    _current = lectures[index];
    await _loadCurrentProgress();
    notifyListeners();
  }

  /// Plays [lecture]; [queue] provides the surrounding list for next/previous.
  Future<void> play(
    Lecture lecture, {
    List<Lecture>? queue,
    bool resume = true,
    bool restart = false,
  }) async {
    final list = (queue == null || queue.isEmpty) ? [lecture] : queue;
    var index = list.indexWhere((l) => l.path == lecture.path);
    if (index < 0) index = 0;

    Duration startAt = Duration.zero;
    if (resume && !restart) {
      final progress = await db.progressFor(lecture.path);
      if (progress != null && !progress.completed && progress.positionMs > 5000) {
        startAt = Duration(milliseconds: progress.positionMs);
      }
    }
    if (!downloads.isDownloaded(lecture.path) && !await downloads.hasNetwork()) {
      snack.value = 'You are offline. Play a downloaded lecture, or reconnect.';
      return;
    }
    await _prepare(list, index: index, startAt: startAt);
  }

  Future<void> playAll(List<Lecture> lectures, {int from = 0}) async {
    if (lectures.isEmpty) return;
    await play(lectures[from], queue: lectures);
  }

  Future<void> togglePlayPause() async {
    if (handler.playbackState.value.playing) {
      await handler.pause();
    } else {
      if (_current == null) {
        final first = _continueList.isNotEmpty
            ? catalog.lecture(_continueList.first.path)
            : null;
        if (first != null) {
          await play(first);
          return;
        }
      }
      await handler.play();
    }
  }

  Future<void> addToQueue(Lecture lecture) async {
    await handler.addToQueue(await _toRequest(lecture));
    snack.value = 'Added to queue';
  }

  Future<void> playNext(Lecture lecture) async {
    await handler.playNextInQueue(await _toRequest(lecture));
    snack.value = 'Playing next';
  }

  Future<void> setSpeed(double speed) async {
    await settings.setSpeed(speed);
    await handler.setSpeed(speed);
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Progress tracking
  // -------------------------------------------------------------------------

  void _startTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 5), (_) => _persist());
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// Writes listening time. [deltaMs] is capped at the tick interval so
  /// seeking forward never inflates statistics.
  Future<void> _persist({bool force = false}) async {
    final lecture = _current;
    if (lecture == null) return;
    final position = handler.position;
    final duration = handler.duration ?? Duration.zero;
    final playing = handler.playbackState.value.playing;

    var deltaMs = 0;
    if (playing) {
      final raw = position - _lastTickPosition;
      if (raw > Duration.zero && raw <= const Duration(seconds: 12)) {
        deltaMs = raw.inMilliseconds;
      }
    }
    _lastTickPosition = position;

    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && deltaMs == 0 && now - _lastPersist < 15000) return;
    _lastPersist = now;

    final durationMs = duration.inMilliseconds;
    final nearEnd = durationMs > 0 &&
        position.inMilliseconds >= durationMs - 15000 &&
        position.inMilliseconds > 0;

    await db.recordProgress(
      path: lecture.path,
      kind: lecture.meta.kind,
      positionMs: position.inMilliseconds,
      durationMs: durationMs,
      deltaMs: deltaMs,
      newSession: !_sessionCounted,
      completed: nearEnd,
    );
    _sessionCounted = true;
    await _loadCurrentProgress();
    await refreshLibraryState();
  }

  Future<void> _onCompleted(String path) async {
    final lecture = catalog.lecture(path);
    if (lecture == null) return;
    await db.recordProgress(
      path: path,
      kind: lecture.meta.kind,
      positionMs: handler.duration?.inMilliseconds ?? 0,
      durationMs: handler.duration?.inMilliseconds ?? 0,
      deltaMs: 0,
      newSession: false,
      completed: true,
    );
    await refreshLibraryState();
    final goal = settings.goalMs;
    if (goal > 0 && _stats.todayMs >= goal) {
      snack.value = "Today's hearing complete.";
    }
  }

  /// Called when the app is paused or closed.
  Future<void> flush() => _persist(force: true);

  Future<void> markCompleted(String path, bool completed) async {
    await db.markCompleted(path, completed);
    await refreshLibraryState();
    await _loadCurrentProgress();
  }

  Future<void> clearProgress(String path) async {
    await db.clearProgress(path);
    await refreshLibraryState();
    await _loadCurrentProgress();
  }

  // -------------------------------------------------------------------------
  // Favorites, playlists, bookmarks
  // -------------------------------------------------------------------------

  Future<void> toggleFavorite(String path) async {
    final added = await db.toggleFavorite(path);
    _favorites = await db.favorites();
    snack.value = added ? 'Saved to favourites' : 'Removed from favourites';
    notifyListeners();
  }

  Future<List<Lecture>> favoriteLectures() async {
    final paths = await db.favoritesOrdered();
    return [
      for (final p in paths)
        if (catalog.lecture(p) != null) catalog.lecture(p)!,
    ];
  }

  Future<List<Lecture>> playlistLectures(int id) async {
    final paths = await db.playlistItems(id);
    return [
      for (final p in paths)
        if (catalog.lecture(p) != null) catalog.lecture(p)!,
    ];
  }

  Future<void> addBookmark({String? note}) async {
    final lecture = _current;
    if (lecture == null) return;
    final at = handler.position;
    await db.addBookmark(lecture.path, at.inMilliseconds, note ?? '');
    snack.value = 'Bookmarked at ${fmtClock(at)}';
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Views
  // -------------------------------------------------------------------------

  Future<List<LectureView>> viewsFor(List<Lecture> lectures) async {
    final progress = await db.progressForAll([for (final l in lectures) l.path]);
    return [for (final l in lectures) LectureView(l, progress[l.path])];
  }

  /// Today's goal progress as a 0..1 fraction (1 when no goal is set).
  double get goalFraction {
    final goal = settings.goalMs;
    if (goal <= 0) return 0;
    return (_stats.todayMs / goal).clamp(0.0, 1.0);
  }

  bool get goalReached => settings.goalMs > 0 && _stats.todayMs >= settings.goalMs;

  /// "Hear today" picks, excluding whatever is already in Continue Listening.
  List<({String reason, Lecture lecture})> todaySuggestions() {
    final exclude = {for (final p in _continueList) p.path};
    final affinity = _recent.isEmpty ? null : catalog.lecture(_recent.first.path)?.meta.kind;
    return catalog.suggestions(
      today: DateTime.now(),
      exclude: exclude,
      affinityKind: affinity,
    );
  }

  @override
  void dispose() {
    _stopTicker();
    snack.dispose();
    super.dispose();
  }
}
