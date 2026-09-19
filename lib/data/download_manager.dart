import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'database.dart';
import 'models.dart';
import 'settings.dart';

/// Downloads lectures for offline hearing.
///
/// One transfer runs at a time so a slow connection is never saturated.
/// Transfers resume from the bytes already on disk using an HTTP Range
/// request, so an interrupted download is never restarted from zero.
/// Nothing is ever downloaded automatically or in bulk.
class DownloadManager extends ChangeNotifier {
  DownloadManager({
    required this.db,
    required this.settings,
    HttpClient? client,
    Connectivity? connectivity,
  })  : _client = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 20)),
        _connectivity = connectivity ?? Connectivity();

  final AppDatabase db;
  final SettingsStore settings;
  final HttpClient _client;
  final Connectivity _connectivity;

  final Map<String, DownloadRecord> _records = {};
  final List<String> _queue = [];
  String? _activePath;
  bool _pumping = false;
  bool _cancelActive = false;
  Directory? _dir;

  Map<String, DownloadRecord> get records => Map.unmodifiable(_records);
  String? get activePath => _activePath;
  int get queuedCount => _queue.length + (_activePath == null ? 0 : 1);

  DownloadRecord? recordFor(String path) => _records[path];
  bool isDownloaded(String path) => _records[path]?.state == DownloadState.done;

  Future<void> load() async {
    _dir = await _downloadDir();
    _records
      ..clear()
      ..addAll(await db.downloads());
    // A transfer interrupted by the process dying resumes on demand, not
    // silently, so nothing uses data without the user asking.
    for (final entry in _records.entries.toList()) {
      if (entry.value.state == DownloadState.running ||
          entry.value.state == DownloadState.queued) {
        final paused = entry.value.copyWith(state: DownloadState.paused);
        _records[entry.key] = paused;
        await db.putDownload(paused);
      }
      if (entry.value.state == DownloadState.done) {
        final f = File(entry.value.filePath);
        if (!await f.exists()) {
          _records.remove(entry.key);
          await db.deleteDownload(entry.key);
        }
      }
    }
    notifyListeners();
  }

  Future<Directory> _downloadDir() async {
    if (_dir != null) return _dir!;
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'lectures'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return _dir = dir;
  }

  String _fileNameFor(Lecture lecture) {
    final safe = lecture.path
        .replaceAll(RegExp(r'^/'), '')
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
    return safe.length <= 180 ? safe : safe.substring(safe.length - 180);
  }

  /// Local file for an already-downloaded lecture, else null.
  File? fileFor(String path) {
    final r = _records[path];
    if (r == null || r.state != DownloadState.done) return null;
    return File(r.filePath);
  }

  Future<bool> onWifi() async {
    final result = await _connectivity.checkConnectivity();
    return result.contains(ConnectivityResult.wifi) ||
        result.contains(ConnectivityResult.ethernet);
  }

  Future<bool> hasNetwork() async {
    final result = await _connectivity.checkConnectivity();
    return !result.contains(ConnectivityResult.none) && result.isNotEmpty;
  }

  /// Queues [lecture]. Returns an error message, or null on success.
  Future<String?> enqueue(Lecture lecture, {bool force = false}) async {
    final existing = _records[lecture.path];
    if (existing?.state == DownloadState.done) return null;
    if (!await hasNetwork()) return 'No connection. Try again when you are online.';
    if (!force && settings.wifiOnlyDownloads && !await onWifi()) {
      return 'Wi-Fi only is on. Connect to Wi-Fi, or download anyway from settings.';
    }
    final dir = await _downloadDir();
    final record = (existing ??
            DownloadRecord(
              path: lecture.path,
              state: DownloadState.queued,
              receivedBytes: 0,
              totalBytes: lecture.sizeBytes,
              filePath: p.join(dir.path, _fileNameFor(lecture)),
              updatedAt: DateTime.now().millisecondsSinceEpoch,
            ))
        .copyWith(state: DownloadState.queued, error: '');
    _records[lecture.path] = record;
    await db.putDownload(record);
    if (!_queue.contains(lecture.path) && _activePath != lecture.path) {
      _queue.add(lecture.path);
    }
    notifyListeners();
    unawaited(_pump(lecture));
    return null;
  }

  final Map<String, Lecture> _pending = {};

  Future<void> _pump(Lecture justAdded) async {
    _pending[justAdded.path] = justAdded;
    if (_pumping) return;
    _pumping = true;
    try {
      while (_queue.isNotEmpty) {
        final path = _queue.removeAt(0);
        final lecture = _pending[path];
        if (lecture == null) continue;
        await _run(lecture);
      }
    } finally {
      _pumping = false;
      _activePath = null;
      notifyListeners();
    }
  }

  Future<void> _run(Lecture lecture) async {
    _activePath = lecture.path;
    _cancelActive = false;
    final existing = _records[lecture.path];
    if (existing == null || existing.state == DownloadState.done) return;
    var record = existing;

    final partial = File('${record.filePath}.part');
    var already = await partial.exists() ? await partial.length() : 0;
    if (already > 0 && record.totalBytes > 0 && already >= record.totalBytes) {
      already = 0;
      await partial.delete();
    }

    record = record.copyWith(state: DownloadState.running, receivedBytes: already);
    _records[lecture.path] = record;
    await db.putDownload(record);
    notifyListeners();

    IOSink? sink;
    try {
      final req = await _client.getUrl(lecture.streamUri);
      req.headers.set(HttpHeaders.userAgentHeader, 'Shravanam/1.0 (Android)');
      if (already > 0) req.headers.set(HttpHeaders.rangeHeader, 'bytes=$already-');
      final res = await req.close().timeout(const Duration(seconds: 40));

      if (res.statusCode == 200 && already > 0) {
        // Server ignored the range: start over rather than corrupt the file.
        already = 0;
        if (await partial.exists()) await partial.delete();
      } else if (res.statusCode != 200 && res.statusCode != 206) {
        await res.drain<void>();
        throw HttpException('Server returned ${res.statusCode}');
      }

      final total = already + (res.contentLength > 0 ? res.contentLength : 0);
      record = record.copyWith(
        totalBytes: total > 0 ? total : record.totalBytes,
        receivedBytes: already,
      );
      _records[lecture.path] = record;

      sink = partial.openWrite(mode: already > 0 ? FileMode.append : FileMode.write);
      var received = already;
      var lastNotify = DateTime.now();

      await for (final chunk in res) {
        if (_cancelActive) break;
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastNotify).inMilliseconds > 400) {
          lastNotify = now;
          record = record.copyWith(receivedBytes: received);
          _records[lecture.path] = record;
          notifyListeners();
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (_cancelActive) {
        record = record.copyWith(state: DownloadState.paused, receivedBytes: received);
        _records[lecture.path] = record;
        await db.putDownload(record);
        notifyListeners();
        return;
      }

      await partial.rename(record.filePath);
      record = record.copyWith(
        state: DownloadState.done,
        receivedBytes: received,
        totalBytes: received,
      );
      _records[lecture.path] = record;
      await db.putDownload(record);
      notifyListeners();
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      final failed = _records[lecture.path]?.copyWith(
        state: DownloadState.failed,
        error: _friendlyError(e),
      );
      if (failed != null) {
        _records[lecture.path] = failed;
        await db.putDownload(failed);
      }
      notifyListeners();
    }
  }

  String _friendlyError(Object e) {
    if (e is SocketException) return 'Connection lost';
    if (e is TimeoutException) return 'The server took too long';
    if (e is HttpException) return e.message;
    return 'Download failed';
  }

  /// Pauses the active transfer (keeps bytes already fetched).
  Future<void> pause(String path) async {
    if (_activePath == path) {
      _cancelActive = true;
      return;
    }
    _queue.remove(path);
    final record = _records[path];
    if (record != null) {
      final paused = record.copyWith(state: DownloadState.paused);
      _records[path] = paused;
      await db.putDownload(paused);
      notifyListeners();
    }
  }

  Future<String?> resume(Lecture lecture) => enqueue(lecture);

  /// Cancels and removes partial bytes.
  Future<void> cancel(String path) async {
    if (_activePath == path) _cancelActive = true;
    _queue.remove(path);
    final record = _records.remove(path);
    if (record != null) {
      final partial = File('${record.filePath}.part');
      if (await partial.exists()) await partial.delete();
      await db.deleteDownload(path);
    }
    notifyListeners();
  }

  /// Deletes a completed download.
  Future<void> delete(String path) async {
    final record = _records.remove(path);
    if (record != null) {
      final f = File(record.filePath);
      if (await f.exists()) await f.delete();
      final partial = File('${record.filePath}.part');
      if (await partial.exists()) await partial.delete();
      await db.deleteDownload(path);
    }
    notifyListeners();
  }

  Future<void> deleteAll() async {
    for (final path in _records.keys.toList()) {
      await delete(path);
    }
  }

  int get usedBytes => _records.values
      .where((r) => r.state == DownloadState.done)
      .fold<int>(0, (a, r) => a + r.totalBytes);

  int get downloadedCount =>
      _records.values.where((r) => r.state == DownloadState.done).length;

  @override
  void dispose() {
    _client.close(force: true);
    super.dispose();
  }
}
