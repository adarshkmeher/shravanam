import '../core/format.dart';
import 'lecture_meta.dart';

/// Canonical source constants. All audio is streamed from ISKCON Desire Tree.
class Source {
  static const host = 'audio.iskcondesiretree.com';
  static const origin = 'https://audio.iskcondesiretree.com';
  static const root = '/01_-_Srila_Prabhupada/01_-_Lectures/01_-_English';
  static const topicRoot = '$root/01_-_Topic_wise';
  static const monthRoot = '$root/02_-_Month_wise';
  static const siteUrl = 'https://audio.iskcondesiretree.com/index.php';
  static const browseUrl =
      'https://audio.iskcondesiretree.com/index.php?q=f&f=%2F01_-_Srila_Prabhupada%2F01_-_Lectures%2F01_-_English';
}

/// A single lecture. [path] is the server-relative path and the stable id.
class Lecture {
  Lecture({
    required this.path,
    required this.folder,
    required this.fileName,
    required this.sizeBytes,
    required this.meta,
    required this.searchBlob,
  });

  final String path;
  final String folder;
  final String fileName;
  final int sizeBytes;
  final LectureMeta meta;

  /// Pre-normalised text used by the local search index.
  final String searchBlob;

  factory Lecture.fromPath({
    required String path,
    required int sizeBytes,
    String? topicHint,
  }) {
    final slash = path.lastIndexOf('/');
    final folder = slash <= 0 ? '' : path.substring(0, slash);
    final fileName = path.substring(slash + 1);
    final hint = topicHint ?? _topicHintFor(folder);
    final meta = parseLectureFilename(fileName, topicHint: hint);
    final blob = normalizeForSearch([
      stripExtension(fileName).replaceAll(RegExp(r'[_-]+'), ' '),
      meta.kind,
      Kinds.aliases[meta.kind] ?? '',
      meta.ref ?? '',
      meta.place ?? '',
      meta.title ?? '',
      meta.date ?? '',
      meta.date == null ? '' : monthName(int.parse(meta.date!.substring(5, 7))),
      meta.language ?? '',
      folder.split('/').map(prettifySegment).join(' '),
    ].join(' '));
    return Lecture(
      path: path,
      folder: folder,
      fileName: fileName,
      sizeBytes: sizeBytes,
      meta: meta,
      searchBlob: blob,
    );
  }

  static String? _topicHintFor(String folder) {
    if (!folder.startsWith(Source.topicRoot)) return null;
    final rest = folder.substring(Source.topicRoot.length + 1).split('/');
    return rest.isEmpty ? null : prettifySegment(rest.first);
  }

  /// Direct streaming URL on the source server.
  Uri get streamUri => Uri.parse('${Source.origin}${_encodePath(path)}');

  static String _encodePath(String p) =>
      p.split('/').map(Uri.encodeComponent).join('/');

  bool get isTopicWise => folder.startsWith(Source.topicRoot);

  /// Primary line shown in lists.
  String get title {
    final t = meta.title;
    if (t != null && t.isNotEmpty) return t;
    final parts = <String>[meta.kind];
    if (meta.ref != null) parts.add(meta.ref!);
    if (meta.place != null) parts.add(meta.place!);
    if (meta.ref == null && meta.place == null && meta.date != null) {
      parts.add(fmtIsoDate(meta.date));
    }
    return parts.join(' · ');
  }

  /// Secondary line: scripture reference, place and date.
  String get subtitle {
    final parts = <String>[];
    if (meta.ref != null) {
      parts.add('${meta.kind} ${meta.ref}');
    } else {
      parts.add(meta.kind);
    }
    if (meta.place != null) parts.add(meta.place!);
    if (meta.date != null) parts.add(fmtIsoDate(meta.date));
    if (meta.language != null) parts.add(meta.language!);
    return parts.join(' · ');
  }

  /// Used as the media-notification artist line.
  String get contextLine {
    final parts = <String>[];
    if (meta.place != null) parts.add(meta.place!);
    if (meta.date != null) parts.add(fmtIsoDate(meta.date));
    if (parts.isEmpty) parts.add(meta.kind);
    return parts.join(' · ');
  }

  /// Rough duration estimate from file size, used only before first playback
  /// (the source exposes no duration). Most files are 32 kbps mono ≈ 4 KB/s.
  Duration get estimatedDuration =>
      Duration(seconds: sizeBytes <= 0 ? 0 : (sizeBytes / 4000).round());
}

/// A node in the browse tree.
class FolderNode {
  FolderNode({
    required this.path,
    required this.name,
    required this.childFolders,
    required this.fileCount,
    required this.totalFileCount,
  });

  final String path;
  final String name;
  final List<String> childFolders;
  final int fileCount;

  /// Files in this folder and all descendants.
  final int totalFileCount;

  bool get isLeaf => childFolders.isEmpty;
}

/// Per-lecture listening progress.
class Progress {
  const Progress({
    required this.path,
    required this.positionMs,
    required this.durationMs,
    required this.completed,
    required this.sessions,
    required this.listenedMs,
    required this.lastPlayedAt,
    required this.firstPlayedAt,
  });

  final String path;
  final int positionMs;
  final int durationMs;
  final bool completed;
  final int sessions;

  /// Actual time listened (sums repeats), not the furthest position.
  final int listenedMs;
  final int lastPlayedAt;
  final int firstPlayedAt;

  double get fraction =>
      durationMs <= 0 ? 0 : (positionMs / durationMs).clamp(0.0, 1.0);

  int get percent => (fraction * 100).round();

  bool get started => positionMs > 5000 && !completed;

  Map<String, Object?> toMap() => {
        'path': path,
        'position_ms': positionMs,
        'duration_ms': durationMs,
        'completed': completed ? 1 : 0,
        'sessions': sessions,
        'listened_ms': listenedMs,
        'last_played_at': lastPlayedAt,
        'first_played_at': firstPlayedAt,
      };

  static Progress fromMap(Map<String, Object?> m) => Progress(
        path: m['path'] as String,
        positionMs: (m['position_ms'] as int?) ?? 0,
        durationMs: (m['duration_ms'] as int?) ?? 0,
        completed: ((m['completed'] as int?) ?? 0) == 1,
        sessions: (m['sessions'] as int?) ?? 0,
        listenedMs: (m['listened_ms'] as int?) ?? 0,
        lastPlayedAt: (m['last_played_at'] as int?) ?? 0,
        firstPlayedAt: (m['first_played_at'] as int?) ?? 0,
      );
}

/// A lecture plus its progress, for list rendering.
class LectureView {
  const LectureView(this.lecture, this.progress);
  final Lecture lecture;
  final Progress? progress;

  Duration get duration {
    final ms = progress?.durationMs ?? 0;
    return ms > 0 ? Duration(milliseconds: ms) : lecture.estimatedDuration;
  }

  Duration get position => Duration(milliseconds: progress?.positionMs ?? 0);
  bool get completed => progress?.completed ?? false;
  bool get inProgress => progress?.started ?? false;
}

enum DownloadState { none, queued, running, paused, done, failed }

class DownloadRecord {
  const DownloadRecord({
    required this.path,
    required this.state,
    required this.receivedBytes,
    required this.totalBytes,
    required this.filePath,
    required this.updatedAt,
    this.error,
  });

  final String path;
  final DownloadState state;
  final int receivedBytes;
  final int totalBytes;
  final String filePath;
  final int updatedAt;
  final String? error;

  double get fraction =>
      totalBytes <= 0 ? 0 : (receivedBytes / totalBytes).clamp(0.0, 1.0);

  DownloadRecord copyWith({
    DownloadState? state,
    int? receivedBytes,
    int? totalBytes,
    String? error,
  }) =>
      DownloadRecord(
        path: path,
        state: state ?? this.state,
        receivedBytes: receivedBytes ?? this.receivedBytes,
        totalBytes: totalBytes ?? this.totalBytes,
        filePath: filePath,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        error: error ?? this.error,
      );

  Map<String, Object?> toMap() => {
        'path': path,
        'state': state.name,
        'received_bytes': receivedBytes,
        'total_bytes': totalBytes,
        'file_path': filePath,
        'updated_at': updatedAt,
        'error': error,
      };

  static DownloadRecord fromMap(Map<String, Object?> m) => DownloadRecord(
        path: m['path'] as String,
        state: DownloadState.values.firstWhere(
          (s) => s.name == m['state'],
          orElse: () => DownloadState.none,
        ),
        receivedBytes: (m['received_bytes'] as int?) ?? 0,
        totalBytes: (m['total_bytes'] as int?) ?? 0,
        filePath: (m['file_path'] as String?) ?? '',
        updatedAt: (m['updated_at'] as int?) ?? 0,
        error: m['error'] as String?,
      );
}

class Bookmark {
  const Bookmark({
    required this.id,
    required this.path,
    required this.positionMs,
    required this.note,
    required this.createdAt,
  });

  final int id;
  final String path;
  final int positionMs;
  final String note;
  final int createdAt;
}

class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.itemCount,
  });

  final int id;
  final String name;
  final int createdAt;
  final int itemCount;
}

/// Aggregated listening statistics.
class Stats {
  const Stats({
    required this.todayMs,
    required this.weekMs,
    required this.monthMs,
    required this.totalMs,
    required this.completedCount,
    required this.startedCount,
    required this.currentStreak,
    required this.longestStreak,
    required this.last14Days,
    required this.topKinds,
  });

  final int todayMs;
  final int weekMs;
  final int monthMs;
  final int totalMs;
  final int completedCount;
  final int startedCount;
  final int currentStreak;
  final int longestStreak;

  /// Oldest first: (day, milliseconds).
  final List<MapEntry<DateTime, int>> last14Days;
  final List<MapEntry<String, int>> topKinds;

  static const empty = Stats(
    todayMs: 0,
    weekMs: 0,
    monthMs: 0,
    totalMs: 0,
    completedCount: 0,
    startedCount: 0,
    currentStreak: 0,
    longestStreak: 0,
    last14Days: [],
    topKinds: [],
  );
}
