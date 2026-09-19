import 'package:flutter/material.dart';

import '../data/app_controller.dart';
import '../data/models.dart';
import 'widgets.dart';

/// Hierarchical browsing: Topic → Category → Lecture, or calendar day.
class BrowseScreen extends StatelessWidget {
  const BrowseScreen({
    super.key,
    required this.controller,
    required this.onOpenPlayer,
    required this.onOpenSearch,
  });

  final AppController controller;
  final VoidCallback onOpenPlayer;
  final VoidCallback onOpenSearch;

  @override
  Widget build(BuildContext context) {
    return FolderScreen(
      controller: controller,
      path: Source.root,
      title: 'Browse',
      isRoot: true,
      onOpenPlayer: onOpenPlayer,
      onOpenSearch: onOpenSearch,
    );
  }
}

class FolderScreen extends StatefulWidget {
  const FolderScreen({
    super.key,
    required this.controller,
    required this.path,
    required this.title,
    required this.onOpenPlayer,
    this.onOpenSearch,
    this.isRoot = false,
  });

  final AppController controller;
  final String path;
  final String title;
  final bool isRoot;
  final VoidCallback onOpenPlayer;
  final VoidCallback? onOpenSearch;

  @override
  State<FolderScreen> createState() => _FolderScreenState();
}

class _FolderScreenState extends State<FolderScreen> {
  List<LectureView> _views = const [];
  bool _loading = true;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final lectures = c.catalog.lecturesIn(widget.path);
    final views = await c.viewsFor(lectures);
    if (!mounted) return;
    setState(() {
      _views = views;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final folders = c.catalog.childrenOf(widget.path);
    final node = c.catalog.folder(widget.path);

    final body = CustomScrollView(
      slivers: [
        SliverAppBar(
          floating: true,
          automaticallyImplyLeading: !widget.isRoot,
          title: Text(widget.title),
          actions: [
            if (widget.onOpenSearch != null)
              IconButton(
                tooltip: 'Search',
                onPressed: widget.onOpenSearch,
                icon: const Icon(Icons.search),
              ),
            if (_views.isNotEmpty)
              IconButton(
                tooltip: 'Play all',
                onPressed: () async {
                  await c.playAll([for (final v in _views) v.lecture]);
                  widget.onOpenPlayer();
                },
                icon: const Icon(Icons.playlist_play),
              ),
          ],
        ),
        if (widget.isRoot)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                c.catalog.describeCoverage(),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else if (node != null && node.totalFileCount > 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                '${node.totalFileCount} lectures',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        if (folders.isNotEmpty)
          SliverList.separated(
            itemCount: folders.length,
            separatorBuilder: (context, i) => const Divider(indent: 56),
            itemBuilder: (context, i) {
              final folder = folders[i];
              return ListTile(
                leading: Icon(_iconFor(folder, widget.isRoot)),
                title: Text(folder.name),
                subtitle: Text(_describe(folder)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => FolderScreen(
                      controller: c,
                      path: folder.path,
                      title: folder.name,
                      onOpenPlayer: widget.onOpenPlayer,
                    ),
                  ),
                ),
              );
            },
          ),
        if (_loading && folders.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        if (_views.isNotEmpty) ...[
          if (folders.isNotEmpty)
            const SliverToBoxAdapter(child: SectionHeader('Lectures here')),
          SliverList.builder(
            itemCount: _views.length,
            itemBuilder: (context, i) {
              final view = _views[i];
              return LectureTile(
                view: view,
                isFavorite: c.isFavorite(view.lecture.path),
                isDownloaded: c.downloads.isDownloaded(view.lecture.path),
                isPlaying: c.current?.path == view.lecture.path,
                onTap: () async {
                  await c.play(
                    view.lecture,
                    queue: [for (final v in _views) v.lecture],
                  );
                  widget.onOpenPlayer();
                },
                onMore: () => showLectureActions(
                  context,
                  controller: c,
                  lecture: view.lecture,
                  queue: [for (final v in _views) v.lecture],
                  onChanged: _load,
                ),
              );
            },
          ),
        ],
        if (!_loading && _views.isEmpty && folders.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.folder_open,
              title: 'Nothing here',
              message: 'This folder is empty in the source library.',
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );

    return widget.isRoot ? body : Scaffold(body: body);
  }

  static IconData _iconFor(FolderNode folder, bool isRoot) {
    if (isRoot) {
      return folder.path.contains('Month_wise')
          ? Icons.calendar_month_outlined
          : Icons.category_outlined;
    }
    if (RegExp(r'^\d+$').hasMatch(folder.name)) return Icons.today_outlined;
    if (folder.name.startsWith('Chapter') || folder.name.startsWith('Canto')) {
      return Icons.menu_book_outlined;
    }
    return folder.isLeaf ? Icons.folder_outlined : Icons.folder_copy_outlined;
  }

  static String _describe(FolderNode folder) {
    final parts = <String>[];
    if (folder.childFolders.isNotEmpty) {
      parts.add('${folder.childFolders.length} sections');
    }
    if (folder.totalFileCount > 0) {
      parts.add('${folder.totalFileCount} lectures');
    }
    return parts.join(' · ');
  }
}

/// A plain list of lectures with a title, used by favourites, downloads,
/// history, playlists and "on this day".
class LectureListScreen extends StatefulWidget {
  const LectureListScreen({
    super.key,
    required this.controller,
    required this.title,
    required this.load,
    required this.onOpenPlayer,
    this.subtitle,
    this.emptyIcon = Icons.inbox_outlined,
    this.emptyTitle = 'Nothing here yet',
    this.emptyMessage,
    this.actions,
    this.allowReorder = false,
    this.onReorder,
    this.onRemove,
  });

  final AppController controller;
  final String title;
  final String? subtitle;
  final Future<List<Lecture>> Function() load;
  final VoidCallback onOpenPlayer;
  final IconData emptyIcon;
  final String emptyTitle;
  final String? emptyMessage;
  final List<Widget>? actions;
  final bool allowReorder;
  final Future<void> Function(List<Lecture> ordered)? onReorder;
  final Future<void> Function(Lecture lecture)? onRemove;

  @override
  State<LectureListScreen> createState() => _LectureListScreenState();
}

class _LectureListScreenState extends State<LectureListScreen> {
  List<LectureView> _views = const [];
  bool _loading = true;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final lectures = await widget.load();
    final views = await c.viewsFor(lectures);
    if (!mounted) return;
    setState(() {
      _views = views;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          ...?widget.actions,
          if (_views.isNotEmpty)
            IconButton(
              tooltip: 'Play all',
              onPressed: () async {
                await c.playAll([for (final v in _views) v.lecture]);
                widget.onOpenPlayer();
              },
              icon: const Icon(Icons.playlist_play),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _views.isEmpty
              ? EmptyState(
                  icon: widget.emptyIcon,
                  title: widget.emptyTitle,
                  message: widget.emptyMessage,
                )
              : widget.allowReorder
                  ? ReorderableListView.builder(
                      itemCount: _views.length,
                      onReorderItem: (oldIndex, newIndex) async {
                        setState(() {
                          final item = _views.removeAt(oldIndex);
                          _views.insert(newIndex, item);
                        });
                        await widget.onReorder
                            ?.call([for (final v in _views) v.lecture]);
                      },
                      itemBuilder: (context, i) => _tile(_views[i], key: ValueKey(_views[i].lecture.path)),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        itemCount: _views.length + 1,
                        itemBuilder: (context, i) {
                          if (i == 0 && widget.subtitle != null) {
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                              child: Text(
                                widget.subtitle!,
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color:
                                          Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            );
                          }
                          final index = widget.subtitle != null ? i - 1 : i;
                          if (index < 0 || index >= _views.length) {
                            return const SizedBox(height: 24);
                          }
                          return _tile(_views[index]);
                        },
                      ),
                    ),
    );
  }

  Widget _tile(LectureView view, {Key? key}) {
    final tile = LectureTile(
      key: key,
      view: view,
      isFavorite: c.isFavorite(view.lecture.path),
      isDownloaded: c.downloads.isDownloaded(view.lecture.path),
      isPlaying: c.current?.path == view.lecture.path,
      onTap: () async {
        await c.play(view.lecture, queue: [for (final v in _views) v.lecture]);
        widget.onOpenPlayer();
      },
      onMore: () => showLectureActions(
        context,
        controller: c,
        lecture: view.lecture,
        queue: [for (final v in _views) v.lecture],
        onChanged: _load,
      ),
    );
    if (widget.onRemove == null) return tile;
    return Dismissible(
      key: key ?? ValueKey(view.lecture.path),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: Theme.of(context).colorScheme.errorContainer,
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) async {
        await widget.onRemove!(view.lecture);
        await _load();
      },
      child: tile,
    );
  }
}
