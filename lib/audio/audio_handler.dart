import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../data/models.dart';

/// Extra keys stored on [MediaItem] so the handler can reach app data without
/// depending on the repository layer.
class MediaKeys {
  static const path = 'path';
  static const kind = 'kind';
  static const offline = 'offline';
}

/// A queue entry as the app hands it to the player.
class PlayRequest {
  const PlayRequest({
    required this.lecture,
    required this.uri,
    required this.offline,
  });

  final Lecture lecture;
  final Uri uri;
  final bool offline;

  MediaItem toMediaItem() => MediaItem(
        id: uri.toString(),
        title: lecture.title,
        artist: lecture.contextLine,
        album: lecture.meta.ref == null
            ? lecture.meta.kind
            : '${lecture.meta.kind} ${lecture.meta.ref}',
        duration: null,
        extras: {
          MediaKeys.path: lecture.path,
          MediaKeys.kind: lecture.meta.kind,
          MediaKeys.offline: offline,
        },
      );
}

/// Background audio handler.
///
/// Owns a single [AudioPlayer] and mirrors its state into the system media
/// session so lock-screen, notification, headset and Bluetooth controls all
/// work, and playback continues when the UI is gone.
class LectureAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  LectureAudioHandler() {
    _init();
  }

  final AudioPlayer _player = AudioPlayer(
    handleInterruptions: true,
    androidApplyAudioAttributes: true,
    handleAudioSessionActivation: true,
  );

  /// Emits the path of a lecture whose playback just finished.
  final completedController = StreamController<String>.broadcast();

  /// Emits a user-readable message when playback fails.
  final errorController = StreamController<String>.broadcast();

  /// Remaining sleep-timer time, or null when no timer is set.
  final ValueNotifier<Duration?> sleepRemaining = ValueNotifier(null);

  /// True when the sleep timer is set to stop at the end of the lecture.
  final ValueNotifier<bool> sleepAtTrackEnd = ValueNotifier(false);

  Timer? _sleepTimer;
  DateTime? _sleepDeadline;
  int _skipForward = 30;
  int _skipBack = 15;
  bool _notifiedCompletionForCurrent = false;

  AudioPlayer get player => _player;
  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Duration get position => _player.position;
  Duration? get duration => _player.duration;

  Future<void> _init() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.speech());

    _player.playbackEventStream.listen(
      (event) => playbackState.add(_transform(event)),
      onError: (Object e, StackTrace s) => _reportError(e),
    );

    _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed &&
          !_notifiedCompletionForCurrent) {
        _notifiedCompletionForCurrent = true;
        final item = mediaItem.value;
        final path = item?.extras?[MediaKeys.path] as String?;
        if (path != null) completedController.add(path);
        if (sleepAtTrackEnd.value) {
          sleepAtTrackEnd.value = false;
          unawaited(pause());
        } else {
          unawaited(_advance());
        }
      }
    });

    _player.durationStream.listen((d) {
      final item = mediaItem.value;
      if (item != null && d != null && item.duration != d) {
        mediaItem.add(item.copyWith(duration: d));
      }
    });

    _player.errorStream.listen(_reportError);
  }

  void _reportError(Object e) {
    final message = switch (e) {
      PlayerException p when p.code == -1004 || p.message?.contains('Unable') == true =>
        'Could not reach the audio server. Check your connection and try again.',
      PlayerException p => p.message == null
          ? 'Playback failed. Please try again.'
          : 'Playback failed: ${p.message}',
      PlayerInterruptedException _ => 'Playback was interrupted.',
      _ => 'Playback failed. Please try again.',
    };
    if (!errorController.isClosed) errorController.add(message);
  }

  PlaybackState _transform(PlaybackEvent event) {
    final playing = _player.playing;
    return PlaybackState(
      controls: [
        MediaControl.rewind,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.fastForward,
        MediaControl.stop,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
        MediaAction.setSpeed,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: switch (_player.processingState) {
        ProcessingState.idle => AudioProcessingState.idle,
        ProcessingState.loading => AudioProcessingState.loading,
        ProcessingState.buffering => AudioProcessingState.buffering,
        ProcessingState.ready => AudioProcessingState.ready,
        ProcessingState.completed => AudioProcessingState.completed,
      },
      playing: playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: _currentIndex,
    );
  }

  // -------------------------------------------------------------------------
  // Queue management
  // -------------------------------------------------------------------------

  final List<PlayRequest> _queue = [];
  int _currentIndex = 0;

  List<PlayRequest> get queueRequests => List.unmodifiable(_queue);
  int get currentIndex => _currentIndex;

  void setSkipDurations({required int forward, required int back}) {
    _skipForward = forward;
    _skipBack = back;
  }

  /// Loads [requests] and begins playing [startIndex] at [startPosition].
  Future<void> setQueueAndPlay(
    List<PlayRequest> requests, {
    int startIndex = 0,
    Duration startPosition = Duration.zero,
    double speed = 1.0,
    bool autoPlay = true,
  }) async {
    if (requests.isEmpty) return;
    _queue
      ..clear()
      ..addAll(requests);
    _currentIndex = startIndex.clamp(0, requests.length - 1);
    queue.add([for (final r in _queue) r.toMediaItem()]);
    await _load(startPosition: startPosition, speed: speed, autoPlay: autoPlay);
  }

  Future<void> _load({
    Duration startPosition = Duration.zero,
    double? speed,
    bool autoPlay = true,
  }) async {
    final request = _queue[_currentIndex];
    _notifiedCompletionForCurrent = false;
    mediaItem.add(request.toMediaItem());
    try {
      await _player.setAudioSource(
        AudioSource.uri(request.uri, tag: request.lecture.path),
        initialPosition: startPosition,
      );
      if (speed != null) await _player.setSpeed(speed);
      if (autoPlay) await _player.play();
    } catch (e) {
      _reportError(e);
    }
  }

  Future<void> addToQueue(PlayRequest request) async {
    _queue.add(request);
    queue.add([for (final r in _queue) r.toMediaItem()]);
  }

  Future<void> playNextInQueue(PlayRequest request) async {
    _queue.insert((_currentIndex + 1).clamp(0, _queue.length), request);
    queue.add([for (final r in _queue) r.toMediaItem()]);
  }

  Future<void> removeQueueIndex(int index) async {
    if (index < 0 || index >= _queue.length || index == _currentIndex) return;
    _queue.removeAt(index);
    if (index < _currentIndex) _currentIndex--;
    queue.add([for (final r in _queue) r.toMediaItem()]);
  }

  Future<void> _advance() async {
    if (_currentIndex + 1 < _queue.length) {
      _currentIndex++;
      await _load();
    } else {
      await _player.pause();
      await _player.seek(Duration.zero);
    }
  }

  @override
  Future<void> skipToNext() async {
    if (_currentIndex + 1 >= _queue.length) return;
    _currentIndex++;
    await _load();
  }

  @override
  Future<void> skipToPrevious() async {
    // Standard behaviour: restart the lecture if we are past the opening.
    if (_player.position > const Duration(seconds: 5)) {
      await _player.seek(Duration.zero);
      return;
    }
    if (_currentIndex == 0) return;
    _currentIndex--;
    await _load();
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _currentIndex = index;
    await _load();
  }

  // -------------------------------------------------------------------------
  // Transport
  // -------------------------------------------------------------------------

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> fastForward() =>
      seek(_clamp(_player.position + Duration(seconds: _skipForward)));

  @override
  Future<void> rewind() => seek(_clamp(_player.position - Duration(seconds: _skipBack)));

  Duration _clamp(Duration d) {
    if (d < Duration.zero) return Duration.zero;
    final total = _player.duration;
    if (total != null && d > total) return total;
    return d;
  }

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> stop() async {
    _cancelSleepTimer();
    await _player.stop();
    await super.stop();
  }

  /// Retries the current item, e.g. after a network error.
  Future<void> retry() async {
    if (_queue.isEmpty) return;
    final at = _player.position;
    await _load(startPosition: at, speed: _player.speed);
  }

  // -------------------------------------------------------------------------
  // Sleep timer
  // -------------------------------------------------------------------------

  void setSleepTimer(Duration? duration, {bool atTrackEnd = false}) {
    _cancelSleepTimer();
    sleepAtTrackEnd.value = atTrackEnd;
    if (atTrackEnd || duration == null) {
      sleepRemaining.value = null;
      return;
    }
    _sleepDeadline = DateTime.now().add(duration);
    sleepRemaining.value = duration;
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      final left = _sleepDeadline!.difference(DateTime.now());
      if (left <= Duration.zero) {
        sleepRemaining.value = null;
        t.cancel();
        unawaited(pause());
      } else {
        sleepRemaining.value = left;
      }
    });
  }

  void _cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepDeadline = null;
    sleepRemaining.value = null;
    sleepAtTrackEnd.value = false;
  }

  void cancelSleepTimer() => _cancelSleepTimer();

  Future<void> disposePlayer() async {
    _cancelSleepTimer();
    await _player.dispose();
    await completedController.close();
    await errorController.close();
  }
}
