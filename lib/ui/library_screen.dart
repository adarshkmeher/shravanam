import 'package:flutter/material.dart';

import '../core/format.dart';
import '../data/app_controller.dart';
import '../data/models.dart';
import 'browse_screen.dart';
import 'widgets.dart';

/// One place for everything the user has saved, downloaded or heard.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.controller,
    required this.onOpenPlayer,
  });

  final AppController controller;
  final VoidCallback onOpenPlayer;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  AppController get c => widget.controller;

  int _favoriteCount = 0;
  int _bookmarkCount = 0;
  int _playlistCount = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final favorites = await c.db.favoritesOrdered();
    final bookmarks = await c.db.bookmarks();
    final playlists = await c.db.playlists();
    if (!mounted) return;
    setState(() {
      _favoriteCount = favorites.length;
      _bookmarkCount = bookmarks.length;
      _playlistCount = playlists.length;
    });
  }

  void _push(Widget screen) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (context) => screen))
        .then((_) => _refresh());
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([c, c.downloads]),
      builder: (context, _) {
        final continueCount = c.continueList.length;
        final downloadCount = c.downloads.downloadedCount;
        return CustomScrollView(
          slivers: [
            const SliverAppBar(floating: true, title: Text('My library')),
            SliverList(
              delegate: SliverChildListDelegate([
                _Row(
                  icon: Icons.play_circle_outline,
                  title: 'Continue listening',
                  count: continueCount,
                  onTap: () => _push(LectureListScreen(
                    controller: c,
                    title: 'Continue listening',
                    onOpenPlayer: widget.onOpenPlayer,
                    emptyIcon: Icons.play_circle_outline,
                    emptyTitle: 'Nothing in progress',
                    emptyMessage: 'Lectures you start will wait for you here.',
                    load: () async {
                      final progress = await c.db.continueListening(limit: 100);
                      return [
                        for (final p in progress)
                          if (c.catalog.lecture(p.path) != null)
                            c.catalog.lecture(p.path)!,
                      ];
                    },
                  )),
                ),
                _Row(
                  icon: Icons.bookmark_outline,
                  title: 'Favourites',
                  count: _favoriteCount,
                  onTap: () => _push(LectureListScreen(
                    controller: c,
                    title: 'Favourites',
                    onOpenPlayer: widget.onOpenPlayer,
                    emptyIcon: Icons.bookmark_outline,
                    emptyTitle: 'No favourites yet',
                    emptyMessage: 'Save a lecture and it will appear here.',
                    load: c.favoriteLectures,
                    onRemove: (lecture) => c.toggleFavorite(lecture.path),
                  )),
                ),
                _Row(
                  icon: Icons.download_outlined,
                  title: 'Downloads',
                  count: downloadCount,
                  subtitle: downloadCount == 0
                      ? null
                      : '${fmtBytes(c.downloads.usedBytes)} on this device',
                  onTap: () => _push(DownloadsScreen(
                    controller: c,
                    onOpenPlayer: widget.onOpenPlayer,
                  )),
                ),
                _Row(
                  icon: Icons.history,
                  title: 'History',
                  count: c.recent.length,
                  onTap: () => _push(LectureListScreen(
                    controller: c,
                    title: 'History',
                    onOpenPlayer: widget.onOpenPlayer,
                    emptyIcon: Icons.history,
                    emptyTitle: 'No history yet',
                    load: () async {
                      final progress = await c.db.recentlyPlayed(limit: 200);
                      return [
                        for (final p in progress)
                          if (c.catalog.lecture(p.path) != null)
                            c.catalog.lecture(p.path)!,
                      ];
                    },
                  )),
                ),
                _Row(
                  icon: Icons.check_circle_outline,
                  title: 'Completed',
                  count: c.stats.completedCount,
                  onTap: () => _push(LectureListScreen(
                    controller: c,
                    title: 'Completed',
                    onOpenPlayer: widget.onOpenPlayer,
                    emptyIcon: Icons.check_circle_outline,
                    emptyTitle: 'None finished yet',
                    load: () async {
                      final progress = await c.db.completedLectures();
                      return [
                        for (final p in progress)
                          if (c.catalog.lecture(p.path) != null)
                            c.catalog.lecture(p.path)!,
                      ];
                    },
                  )),
                ),
                _Row(
                  icon: Icons.queue_music,
                  title: 'Playlists',
                  count: _playlistCount,
                  onTap: () => _push(PlaylistsScreen(
                    controller: c,
                    onOpenPlayer: widget.onOpenPlayer,
                  )),
                ),
                _Row(
                  icon: Icons.bookmarks_outlined,
                  title: 'Bookmarks',
                  count: _bookmarkCount,
                  onTap: () => _push(BookmarksScreen(
                    controller: c,
                    onOpenPlayer: widget.onOpenPlayer,
                  )),
                ),
                const SizedBox(height: 24),
              ]),
            ),
          ],
        );
      },
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.count,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final int count;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (count > 0)
            Text(
              '$count',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right),
        ],
      ),
      onTap: onTap,
    );
  }
}

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({
    super.key,
    required this.controller,
    required this.onOpenPlayer,
  });

  final AppController controller;
  final VoidCallback onOpenPlayer;

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  AppController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: c.downloads,
      builder: (context, _) {
        final records = c.downloads.records.values.toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        final done = [for (final r in records) if (r.state == DownloadState.done) r];
        final active = [for (final r in records) if (r.state != DownloadState.done) r];

        return Scaffold(
          appBar: AppBar(
            title: const Text('Downloads'),
            actions: [
              if (done.isNotEmpty)
                IconButton(
                  tooltip: 'Play all downloaded',
                  onPressed: () async {
                    final lectures = [
                      for (final r in done)
                        if (c.catalog.lecture(r.path) != null) c.catalog.lecture(r.path)!,
                    ];
                    await c.playAll(lectures);
                    widget.onOpenPlayer();
                  },
                  icon: const Icon(Icons.playlist_play),
                ),
              PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value == 'delete_all') {
                    final confirmed = await _confirm(
                      context,
                      'Remove all downloads?',
                      'The lectures stay available online.',
                    );
                    if (confirmed) await c.downloads.deleteAll();
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'delete_all', child: Text('Remove all downloads')),
                ],
              ),
            ],
          ),
          body: records.isEmpty
              ? const EmptyState(
                  icon: Icons.download_outlined,
                  title: 'No downloads',
                  message: 'Download a lecture to hear it without a connection.',
                )
              : ListView(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(
                        '${done.length} downloaded · ${fmtBytes(c.downloads.usedBytes)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    for (final record in active) _ActiveTile(controller: c, record: record),
                    if (active.isNotEmpty && done.isNotEmpty) const Divider(),
                    for (final record in done)
                      Builder(builder: (context) {
                        final lecture = c.catalog.lecture(record.path);
                        if (lecture == null) return const SizedBox.shrink();
                        return LectureTile(
                          view: LectureView(lecture, null),
                          isDownloaded: true,
                          isFavorite: c.isFavorite(lecture.path),
                          isPlaying: c.current?.path == lecture.path,
                          onTap: () async {
                            final lectures = [
                              for (final r in done)
                                if (c.catalog.lecture(r.path) != null)
                                  c.catalog.lecture(r.path)!,
                            ];
                            await c.play(lecture, queue: lectures);
                            widget.onOpenPlayer();
                          },
                          trailing: IconButton(
                            tooltip: 'Remove download',
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: () => c.downloads.delete(record.path),
                          ),
                        );
                      }),
                    const SizedBox(height: 24),
                  ],
                ),
        );
      },
    );
  }
}

class _ActiveTile extends StatelessWidget {
  const _ActiveTile({required this.controller, required this.record});

  final AppController controller;
  final DownloadRecord record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lecture = controller.catalog.lecture(record.path);
    if (lecture == null) return const SizedBox.shrink();

    final label = switch (record.state) {
      DownloadState.running =>
        '${fmtBytes(record.receivedBytes)} of ${fmtBytes(record.totalBytes)}',
      DownloadState.paused => 'Paused · ${fmtBytes(record.receivedBytes)} kept',
      DownloadState.queued => 'Waiting',
      DownloadState.failed => record.error ?? 'Failed',
      _ => '',
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  lecture.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
              if (record.state == DownloadState.running)
                IconButton(
                  tooltip: 'Pause',
                  icon: const Icon(Icons.pause, size: 20),
                  onPressed: () => controller.downloads.pause(record.path),
                )
              else if (record.state == DownloadState.paused ||
                  record.state == DownloadState.failed)
                IconButton(
                  tooltip: 'Resume',
                  icon: const Icon(Icons.play_arrow, size: 20),
                  onPressed: () async {
                    final error = await controller.downloads.resume(lecture);
                    if (error != null && context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(error)));
                    }
                  },
                ),
              IconButton(
                tooltip: 'Cancel',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => controller.downloads.cancel(record.path),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: record.state == DownloadState.queued ? null : record.fraction,
              minHeight: 3,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: record.state == DownloadState.failed
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class PlaylistsScreen extends StatefulWidget {
  const PlaylistsScreen({
    super.key,
    required this.controller,
    required this.onOpenPlayer,
  });

  final AppController controller;
  final VoidCallback onOpenPlayer;

  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  List<Playlist> _playlists = const [];

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final playlists = await c.db.playlists();
    if (!mounted) return;
    setState(() => _playlists = playlists);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Playlists')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final name = await promptForText(
            context,
            title: 'New playlist',
            hint: 'Morning hearing',
          );
          if (name == null || name.trim().isEmpty) return;
          await c.db.createPlaylist(name.trim());
          await _load();
        },
        icon: const Icon(Icons.add),
        label: const Text('New'),
      ),
      body: _playlists.isEmpty
          ? const EmptyState(
              icon: Icons.queue_music,
              title: 'No playlists yet',
              message: 'Group lectures for your morning hearing or commute.',
            )
          : ListView.separated(
              itemCount: _playlists.length,
              separatorBuilder: (context, i) => const Divider(indent: 56),
              itemBuilder: (context, i) {
                final playlist = _playlists[i];
                return ListTile(
                  leading: const Icon(Icons.queue_music),
                  title: Text(playlist.name),
                  subtitle: Text('${playlist.itemCount} lectures'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'rename') {
                        final name = await promptForText(
                          context,
                          title: 'Rename playlist',
                          initial: playlist.name,
                        );
                        if (name != null && name.trim().isNotEmpty) {
                          await c.db.renamePlaylist(playlist.id, name.trim());
                          await _load();
                        }
                      } else if (value == 'delete') {
                        if (!context.mounted) return;
                        final confirmed = await _confirm(
                          context,
                          'Delete “${playlist.name}”?',
                          'The lectures themselves are not affected.',
                        );
                        if (confirmed) {
                          await c.db.deletePlaylist(playlist.id);
                          await _load();
                        }
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'rename', child: Text('Rename')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(
                        builder: (context) => LectureListScreen(
                          controller: c,
                          title: playlist.name,
                          onOpenPlayer: widget.onOpenPlayer,
                          allowReorder: true,
                          emptyIcon: Icons.queue_music,
                          emptyTitle: 'This playlist is empty',
                          emptyMessage:
                              'Add lectures from any list using the ⋮ menu.',
                          load: () => c.playlistLectures(playlist.id),
                          onReorder: (ordered) => c.db.reorderPlaylist(
                            playlist.id,
                            [for (final l in ordered) l.path],
                          ),
                          onRemove: (lecture) =>
                              c.db.removeFromPlaylist(playlist.id, lecture.path),
                        ),
                      ))
                      .then((_) => _load()),
                );
              },
            ),
    );
  }
}

class BookmarksScreen extends StatefulWidget {
  const BookmarksScreen({
    super.key,
    required this.controller,
    required this.onOpenPlayer,
  });

  final AppController controller;
  final VoidCallback onOpenPlayer;

  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen> {
  List<Bookmark> _bookmarks = const [];

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bookmarks = await c.db.bookmarks();
    if (!mounted) return;
    setState(() => _bookmarks = bookmarks);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Bookmarks')),
      body: _bookmarks.isEmpty
          ? const EmptyState(
              icon: Icons.bookmarks_outlined,
              title: 'No bookmarks yet',
              message: 'While hearing, tap the bookmark icon to mark a moment '
                  'and add a note.',
            )
          : ListView.separated(
              itemCount: _bookmarks.length,
              separatorBuilder: (context, i) => const Divider(indent: 16),
              itemBuilder: (context, i) {
                final bookmark = _bookmarks[i];
                final lecture = c.catalog.lecture(bookmark.path);
                return ListTile(
                  title: Text(
                    lecture?.title ?? bookmark.path.split('/').last,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 2),
                      Text(
                        '${fmtClock(Duration(milliseconds: bookmark.positionMs))}'
                        ' · ${fmtRelative(bookmark.createdAt)}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      if (bookmark.note.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(bookmark.note, style: theme.textTheme.bodySmall),
                      ],
                    ],
                  ),
                  isThreeLine: bookmark.note.isNotEmpty,
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'edit') {
                        final note = await promptForText(
                          context,
                          title: 'Edit note',
                          initial: bookmark.note,
                          maxLines: 3,
                        );
                        if (note != null) {
                          await c.db.updateBookmarkNote(bookmark.id, note.trim());
                          await _load();
                        }
                      } else if (value == 'delete') {
                        await c.db.deleteBookmark(bookmark.id);
                        await _load();
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit note')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                  onTap: lecture == null
                      ? null
                      : () async {
                          await c.play(lecture);
                          await c.handler
                              .seek(Duration(milliseconds: bookmark.positionMs));
                          widget.onOpenPlayer();
                        },
                );
              },
            ),
    );
  }
}

Future<bool> _confirm(BuildContext context, String title, String message) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Confirm'),
        ),
      ],
    ),
  );
  return result ?? false;
}
