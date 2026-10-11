import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/lecture_links.dart';
import '../data/app_controller.dart';
import '../data/models.dart';
import 'theme.dart';

/// The Shravanam mark (lotus with sound waves) on its saffron tile, matching
/// the launcher icon.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.26),
        gradient: const LinearGradient(
          begin: Alignment(-0.66, -1),
          end: Alignment(0.66, 1),
          stops: [0, 0.55, 1],
          colors: [Color(0xFFD06E1E), Color(0xFFB2560D), Color(0xFF7A3B12)],
        ),
      ),
      child: Image.asset(
        'assets/brand/mark.png',
        color: const Color(0xFFFBF7F0),
        filterQuality: FilterQuality.medium,
        semanticLabel: 'Shravanam logo',
      ),
    );
  }
}

/// Section heading with an optional trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction, this.subtitle});

  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Text(action!),
            ),
        ],
      ),
    );
  }
}

/// The standard lecture row used in every list.
class LectureTile extends StatelessWidget {
  const LectureTile({
    super.key,
    required this.view,
    required this.onTap,
    this.onMore,
    this.isPlaying = false,
    this.isFavorite = false,
    this.isDownloaded = false,
    this.trailing,
    this.dense = false,
  });

  final LectureView view;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  final bool isPlaying;
  final bool isFavorite;
  final bool isDownloaded;
  final Widget? trailing;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lecture = view.lecture;
    final progress = view.progress;
    final showBar = progress != null && progress.fraction > 0.01 && !view.completed;

    return Semantics(
      button: true,
      label: '${lecture.title}. ${lecture.subtitle}.'
          '${view.completed ? ' Completed.' : ''}'
          '${showBar ? ' ${progress.percent} percent heard.' : ''}',
      child: InkWell(
        onTap: onTap,
        onLongPress: onMore,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, dense ? 10 : 13, 8, dense ? 10 : 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 12),
                child: _Leading(
                  isPlaying: isPlaying,
                  completed: view.completed,
                  kind: lecture.meta.kind,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lecture.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: isPlaying ? FontWeight.w600 : FontWeight.w500,
                        color: isPlaying ? theme.colorScheme.primary : null,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            lecture.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (isDownloaded)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(Icons.download_done,
                                size: 14, color: theme.colorScheme.onSurfaceVariant),
                          ),
                        if (isFavorite)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(Icons.bookmark,
                                size: 14, color: theme.colorScheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                    if (showBar) ...[
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: progress.fraction,
                                minHeight: 3,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            fmtRemaining(view.position, view.duration),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
              if (trailing == null && onMore != null)
                IconButton(
                  onPressed: onMore,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.more_vert, size: 20),
                  tooltip: 'More options',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Leading extends StatelessWidget {
  const _Leading({required this.isPlaying, required this.completed, required this.kind});

  final bool isPlaying;
  final bool completed;
  final String kind;

  static IconData iconFor(String kind) => switch (kind) {
        'Morning Walk' || 'Evening Walk' => Icons.directions_walk,
        'Conversation' => Icons.forum_outlined,
        'Interview' => Icons.mic_none,
        'Festival Lecture' => Icons.celebration_outlined,
        'Story' => Icons.auto_stories_outlined,
        'Arrival Address' => Icons.flight_land,
        'Departure Address' => Icons.flight_takeoff,
        'Initiation' => Icons.local_fire_department_outlined,
        'Darśana' => Icons.visibility_outlined,
        _ => Icons.menu_book_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = completed
        ? Icons.check_circle
        : isPlaying
            ? Icons.graphic_eq
            : iconFor(kind);
    final color = completed
        ? scheme.primary.withValues(alpha: 0.75)
        : isPlaying
            ? scheme.primary
            : scheme.onSurfaceVariant.withValues(alpha: 0.75);
    return SizedBox(width: 24, child: Icon(icon, size: 20, color: color));
  }
}

/// A calm circular indicator for the daily hearing goal.
class GoalRing extends StatelessWidget {
  const GoalRing({
    super.key,
    required this.fraction,
    required this.size,
    this.strokeWidth = 6,
    this.child,
  });

  final double fraction;
  final double size;
  final double strokeWidth;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: fraction.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => CircularProgressIndicator(
                value: value,
                strokeWidth: strokeWidth,
                strokeCap: StrokeCap.round,
                backgroundColor: scheme.primary.withValues(alpha: 0.12),
              ),
            ),
          ),
          ?child,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: theme.colorScheme.onSurfaceVariant),
            Gaps.m,
            Text(title, style: theme.textTheme.titleSmall, textAlign: TextAlign.center),
            if (message != null) ...[
              Gaps.s,
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
            if (action != null) ...[
              Gaps.m,
              FilledButton.tonal(onPressed: onAction, child: Text(action!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Compact player bar shown above the navigation bar.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, required this.controller, required this.onOpen});

  final AppController controller;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final lecture = controller.current;
    if (lecture == null) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.96),
      child: InkWell(
        onTap: onOpen,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StreamBuilder<Duration>(
              stream: controller.handler.positionStream,
              builder: (context, snapshot) {
                final position = snapshot.data ?? Duration.zero;
                final total = controller.handler.duration ?? Duration.zero;
                final value = total.inMilliseconds == 0
                    ? 0.0
                    : (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
                return LinearProgressIndicator(value: value, minHeight: 2);
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          lecture.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        StreamBuilder<Duration>(
                          stream: controller.handler.positionStream,
                          builder: (context, snapshot) {
                            final position = snapshot.data ?? Duration.zero;
                            final total = controller.handler.duration;
                            return Text(
                              total == null
                                  ? lecture.contextLine
                                  : '${fmtClock(position)} / ${fmtClock(total)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  StreamBuilder<PlaybackState>(
                    stream: controller.handler.playbackState,
                    builder: (context, snapshot) {
                      final state = snapshot.data;
                      final playing = state?.playing ?? false;
                      final busy = state?.processingState == AudioProcessingState.loading ||
                          state?.processingState == AudioProcessingState.buffering;
                      return IconButton(
                        iconSize: 32,
                        tooltip: playing ? 'Pause' : 'Play',
                        onPressed: controller.togglePlayPause,
                        icon: busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Icon(playing
                                ? Icons.pause_circle_filled
                                : Icons.play_circle_fill),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet of actions for a lecture.
Future<void> showLectureActions(
  BuildContext context, {
  required AppController controller,
  required Lecture lecture,
  List<Lecture>? queue,
  VoidCallback? onChanged,
}) async {
  final isFav = controller.isFavorite(lecture.path);
  final record = controller.downloads.recordFor(lecture.path);
  final downloaded = record?.state == DownloadState.done;
  final messenger = ScaffoldMessenger.of(context);

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lecture.title,
                    style: Theme.of(sheetContext).textTheme.titleSmall, maxLines: 3),
                const SizedBox(height: 4),
                Text(lecture.subtitle,
                    style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                          color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                        )),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: const Text('Share lecture'),
            onTap: () {
              Navigator.pop(sheetContext);
              shareLecture(context, lecture);
            },
          ),
          ListTile(
            leading: const Icon(Icons.play_arrow),
            title: const Text('Play now'),
            onTap: () {
              Navigator.pop(sheetContext);
              controller.play(lecture, queue: queue);
            },
          ),
          ListTile(
            leading: const Icon(Icons.queue_music),
            title: const Text('Play next'),
            onTap: () {
              Navigator.pop(sheetContext);
              controller.playNext(lecture);
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add),
            title: const Text('Add to queue'),
            onTap: () {
              Navigator.pop(sheetContext);
              controller.addToQueue(lecture);
            },
          ),
          ListTile(
            leading: Icon(isFav ? Icons.bookmark : Icons.bookmark_border),
            title: Text(isFav ? 'Remove from favourites' : 'Save to favourites'),
            onTap: () async {
              Navigator.pop(sheetContext);
              await controller.toggleFavorite(lecture.path);
              onChanged?.call();
            },
          ),
          ListTile(
            leading: Icon(downloaded ? Icons.delete_outline : Icons.download_outlined),
            title: Text(downloaded
                ? 'Remove download (${fmtBytes(record!.totalBytes)})'
                : 'Download for offline'),
            subtitle: downloaded
                ? null
                : Text('About ${fmtBytes(lecture.sizeBytes)}'),
            onTap: () async {
              Navigator.pop(sheetContext);
              if (downloaded) {
                await controller.downloads.delete(lecture.path);
                messenger.showSnackBar(const SnackBar(content: Text('Download removed')));
              } else {
                final error = await controller.downloads.enqueue(lecture);
                messenger.showSnackBar(SnackBar(
                  content: Text(error ?? 'Downloading in the background'),
                ));
              }
              onChanged?.call();
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_play),
            title: const Text('Add to playlist'),
            onTap: () async {
              Navigator.pop(sheetContext);
              if (context.mounted) {
                await showAddToPlaylistSheet(context, controller: controller, lecture: lecture);
              }
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

Future<void> showAddToPlaylistSheet(
  BuildContext context, {
  required AppController controller,
  required Lecture lecture,
}) async {
  final playlists = await controller.db.playlists();
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('New playlist'),
            onTap: () async {
              Navigator.pop(sheetContext);
              final name = await promptForText(
                context,
                title: 'New playlist',
                hint: 'Morning hearing',
              );
              if (name == null || name.trim().isEmpty) return;
              final id = await controller.db.createPlaylist(name.trim());
              await controller.db.addToPlaylist(id, lecture.path);
              messenger.showSnackBar(SnackBar(content: Text('Added to ${name.trim()}')));
            },
          ),
          if (playlists.isNotEmpty) const Divider(),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final playlist in playlists)
                  ListTile(
                    leading: const Icon(Icons.queue_music),
                    title: Text(playlist.name),
                    subtitle: Text('${playlist.itemCount} lectures'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      await controller.db.addToPlaylist(playlist.id, lecture.path);
                      messenger.showSnackBar(
                        SnackBar(content: Text('Added to ${playlist.name}')),
                      );
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

Future<String?> promptForText(
  BuildContext context, {
  required String title,
  String? hint,
  String? initial,
  String confirmLabel = 'Save',
  int maxLines = 1,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLines: maxLines,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
}


Future<void> shareLecture(BuildContext context, Lecture lecture) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await LectureLinks.share(lecture.path, lecture.title);
  } catch (_) {
    if (messenger.mounted) {
      messenger.showSnackBar(const SnackBar(
        content: Text('Unable to share this lecture. Please try again later.'),
      ));
    }
  }
}
