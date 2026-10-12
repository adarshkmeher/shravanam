import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../data/app_controller.dart';
import 'theme.dart';
import 'widgets.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  Duration? _dragging;

  AppController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final lecture = c.current;
        if (lecture == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.headphones_outlined,
              title: 'Nothing is playing',
              message: 'Choose a lecture and it will appear here.',
            ),
          );
        }
        final isFav = c.isFavorite(lecture.path);
        final offline = c.downloads.isDownloaded(lecture.path);

        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.keyboard_arrow_down),
              tooltip: 'Close player',
              onPressed: () => Navigator.maybePop(context),
            ),
            title: Text(lecture.meta.kind, style: theme.textTheme.titleSmall),
            actions: [
              IconButton(
                tooltip: 'Share lecture',
                icon: const Icon(Icons.share_outlined),
                onPressed: () => shareLecture(context, lecture),
              ),
              IconButton(
                tooltip: isFav ? 'Remove from favourites' : 'Save to favourites',
                icon: Icon(isFav ? Icons.bookmark : Icons.bookmark_border),
                onPressed: () => c.toggleFavorite(lecture.path),
              ),
              IconButton(
                tooltip: 'More options',
                icon: const Icon(Icons.more_horiz),
                onPressed: () => showLectureActions(
                  context,
                  controller: c,
                  lecture: lecture,
                  onChanged: () => setState(() {}),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  const Spacer(flex: 2),
                  _Artwork(kind: lecture.meta.kind, offline: offline),
                  const Spacer(),
                  Text(
                    lecture.title,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                      letterSpacing: -0.3,
                    ),
                  ),
                  Gaps.s,
                  Text(
                    lecture.subtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  _Scrubber(
                    controller: c,
                    dragging: _dragging,
                    onDragStart: (d) => setState(() => _dragging = d),
                    onDragUpdate: (d) => setState(() => _dragging = d),
                    onDragEnd: (d) {
                      c.handler.seek(d);
                      setState(() => _dragging = null);
                    },
                  ),
                  Gaps.s,
                  _TransportRow(controller: c),
                  const Spacer(),
                  _BottomBar(controller: c, onChanged: () => setState(() {})),
                  Gaps.s,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.kind, required this.offline});

  final String kind;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 190,
      height: 190,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.primary.withValues(alpha: 0.08),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.22), width: 1.5),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.graphic_eq, size: 62, color: scheme.primary.withValues(alpha: 0.55)),
          if (offline)
            Positioned(
              bottom: 30,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.download_done, size: 13, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text('Offline',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          )),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Scrubber extends StatelessWidget {
  const _Scrubber({
    required this.controller,
    required this.dragging,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  final AppController controller;
  final Duration? dragging;
  final ValueChanged<Duration> onDragStart;
  final ValueChanged<Duration> onDragUpdate;
  final ValueChanged<Duration> onDragEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<Duration>(
      stream: controller.handler.positionStream,
      builder: (context, snapshot) {
        final total = controller.handler.duration ?? Duration.zero;
        final position = dragging ?? snapshot.data ?? Duration.zero;
        final maxMs = total.inMilliseconds.toDouble();
        final value = maxMs <= 0
            ? 0.0
            : position.inMilliseconds.clamp(0, total.inMilliseconds).toDouble();

        return Column(
          children: [
            Slider(
              value: value,
              max: maxMs <= 0 ? 1 : maxMs,
              onChangeStart: maxMs <= 0
                  ? null
                  : (v) => onDragStart(Duration(milliseconds: v.round())),
              onChanged: maxMs <= 0
                  ? null
                  : (v) => onDragUpdate(Duration(milliseconds: v.round())),
              onChangeEnd: maxMs <= 0
                  ? null
                  : (v) => onDragEnd(Duration(milliseconds: v.round())),
              semanticFormatterCallback: (v) =>
                  fmtClock(Duration(milliseconds: v.round())),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(fmtClock(position), style: theme.textTheme.labelMedium),
                  StreamBuilder<PlaybackState>(
                    stream: controller.handler.playbackState,
                    builder: (context, stateSnapshot) {
                      final state = stateSnapshot.data;
                      if (state?.processingState == AudioProcessingState.buffering) {
                        return Text('Buffering…',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ));
                      }
                      return Text(
                        total == Duration.zero
                            ? '--:--'
                            : '−${fmtClock(total - position)}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TransportRow extends StatelessWidget {
  const _TransportRow({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final settings = controller.settings;
    return StreamBuilder<PlaybackState>(
      stream: controller.handler.playbackState,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final playing = state?.playing ?? false;
        final busy = state?.processingState == AudioProcessingState.loading ||
            state?.processingState == AudioProcessingState.buffering;
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              iconSize: 28,
              tooltip: 'Previous lecture',
              onPressed: controller.handler.skipToPrevious,
              icon: const Icon(Icons.skip_previous),
            ),
            _SkipButton(
              seconds: settings.skipBack,
              forward: false,
              onPressed: controller.handler.rewind,
            ),
            SizedBox(
              width: 76,
              height: 76,
              child: Material(
                color: Theme.of(context).colorScheme.primary,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: controller.togglePlayPause,
                  child: Center(
                    child: busy
                        ? SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Theme.of(context).colorScheme.onPrimary,
                            ),
                          )
                        : Icon(
                            playing ? Icons.pause : Icons.play_arrow,
                            size: 38,
                            color: Theme.of(context).colorScheme.onPrimary,
                            semanticLabel: playing ? 'Pause' : 'Play',
                          ),
                  ),
                ),
              ),
            ),
            _SkipButton(
              seconds: settings.skipForward,
              forward: true,
              onPressed: controller.handler.fastForward,
            ),
            IconButton(
              iconSize: 28,
              tooltip: 'Next lecture',
              onPressed: controller.handler.skipToNext,
              icon: const Icon(Icons.skip_next),
            ),
          ],
        );
      },
    );
  }
}

class _SkipButton extends StatelessWidget {
  const _SkipButton({
    required this.seconds,
    required this.forward,
    required this.onPressed,
  });

  final int seconds;
  final bool forward;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: forward ? 'Forward $seconds seconds' : 'Back $seconds seconds',
      child: InkResponse(
        onTap: onPressed,
        radius: 28,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(forward ? Icons.refresh : Icons.refresh,
                  size: 34,
                  textDirection: forward ? TextDirection.ltr : TextDirection.rtl),
              Text(
                '$seconds',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.controller, required this.onChanged});

  final AppController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TextButton.icon(
          onPressed: () => _showSpeedSheet(context),
          icon: const Icon(Icons.speed, size: 18),
          label: Text('${controller.settings.speed.toStringAsFixed(2)}×'),
        ),
        IconButton(
          tooltip: 'Bookmark this moment',
          onPressed: () async {
            final note = await promptForText(
              context,
              title: 'Bookmark at ${fmtClock(controller.handler.position)}',
              hint: 'Optional note',
              confirmLabel: 'Save bookmark',
              maxLines: 3,
            );
            if (note == null) return;
            await controller.addBookmark(note: note.trim());
            onChanged();
          },
          icon: const Icon(Icons.bookmark_add_outlined),
        ),
        IconButton(
          tooltip: 'Queue',
          onPressed: () => _showQueueSheet(context),
          icon: const Icon(Icons.queue_music),
        ),
        ValueListenableBuilder<Duration?>(
          valueListenable: controller.handler.sleepRemaining,
          builder: (context, remaining, _) => TextButton.icon(
            onPressed: () => _showSleepSheet(context),
            icon: Icon(
              Icons.bedtime_outlined,
              size: 18,
              color: remaining != null ? theme.colorScheme.primary : null,
            ),
            label: Text(remaining == null ? 'Sleep' : fmtClock(remaining)),
          ),
        ),
      ],
    );
  }

  void _showSpeedSheet(BuildContext context) {
    const speeds = [0.75, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Playback speed'),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final s in speeds)
                  ChoiceChip(
                    label: Text('${s.toStringAsFixed(2)}×'),
                    selected: (controller.settings.speed - s).abs() < 0.001,
                    onSelected: (_) {
                      controller.setSpeed(s);
                      Navigator.pop(sheetContext);
                      onChanged();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _showSleepSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final minutes in [10, 20, 30, 45, 60])
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: Text('$minutes minutes'),
                onTap: () {
                  controller.handler.setSleepTimer(Duration(minutes: minutes));
                  Navigator.pop(sheetContext);
                },
              ),
            ListTile(
              leading: const Icon(Icons.done_all),
              title: const Text('At the end of this lecture'),
              onTap: () {
                controller.handler.setSleepTimer(null, atTrackEnd: true);
                Navigator.pop(sheetContext);
              },
            ),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('Turn off sleep timer'),
              onTap: () {
                controller.handler.cancelSleepTimer();
                Navigator.pop(sheetContext);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showQueueSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final requests = controller.handler.queueRequests;
        final index = controller.handler.currentIndex;
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * 0.7,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('Up next'),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: requests.length,
                    itemBuilder: (context, i) {
                      final lecture = requests[i].lecture;
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          i == index ? Icons.graphic_eq : Icons.drag_indicator,
                          size: 18,
                        ),
                        title: Text(
                          lecture.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: i == index ? FontWeight.w600 : null,
                          ),
                        ),
                        subtitle: Text(
                          lecture.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () {
                          controller.handler.skipToQueueItem(i);
                          Navigator.pop(sheetContext);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

