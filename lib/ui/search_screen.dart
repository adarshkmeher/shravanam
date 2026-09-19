import 'dart:async';

import 'package:flutter/material.dart';

import '../data/app_controller.dart';
import '../data/models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Local search over the whole index: title, place, date, scripture reference
/// and topic. No network round-trip, so results appear as the user types.
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.controller,
    required this.onOpenPlayer,
  });

  final AppController controller;
  final VoidCallback onOpenPlayer;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _field = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  List<LectureView> _results = const [];
  bool _searching = false;
  String _query = '';

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () => _run(value));
  }

  Future<void> _run(String value) async {
    final query = value.trim();
    setState(() {
      _query = query;
      _searching = query.isNotEmpty;
    });
    if (query.isEmpty) {
      setState(() => _results = const []);
      return;
    }
    final lectures = c.catalog.search(query);
    final views = await c.viewsFor(lectures);
    if (!mounted || _query != query) return;
    setState(() {
      _results = views;
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _field,
          focusNode: _focus,
          onChanged: _onChanged,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Krishna, Bombay 1974, Morning Walk…',
            border: InputBorder.none,
            suffixIcon: _field.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _field.clear();
                      _run('');
                    },
                  ),
          ),
          style: theme.textTheme.titleMedium,
        ),
      ),
      body: _query.isEmpty
          ? _Suggestions(
              suggestions: c.catalog.searchSuggestions,
              onTap: (value) {
                _field.text = value;
                _run(value);
              },
            )
          : _searching
              ? const Center(child: CircularProgressIndicator())
              : _results.isEmpty
                  ? EmptyState(
                      icon: Icons.search_off,
                      title: 'No lectures matched',
                      message: 'Try a place, a year, or a scripture reference '
                          'such as “SB 1.2.6” or “Gita 4.7”.',
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                          child: Row(
                            children: [
                              Text(
                                '${_results.length} result${_results.length == 1 ? '' : 's'}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () async {
                                  await c.playAll([for (final v in _results) v.lecture]);
                                  widget.onOpenPlayer();
                                },
                                icon: const Icon(Icons.playlist_play, size: 18),
                                label: const Text('Play all'),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView.builder(
                            itemCount: _results.length,
                            itemBuilder: (context, i) {
                              final view = _results[i];
                              return LectureTile(
                                view: view,
                                isFavorite: c.isFavorite(view.lecture.path),
                                isDownloaded:
                                    c.downloads.isDownloaded(view.lecture.path),
                                isPlaying: c.current?.path == view.lecture.path,
                                onTap: () async {
                                  await c.play(
                                    view.lecture,
                                    queue: [for (final v in _results) v.lecture],
                                  );
                                  widget.onOpenPlayer();
                                },
                                onMore: () => showLectureActions(
                                  context,
                                  controller: c,
                                  lecture: view.lecture,
                                  queue: [for (final v in _results) v.lecture],
                                  onChanged: () => _run(_query),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
    );
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.suggestions, required this.onTap});

  final List<String> suggestions;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Try searching for',
          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        Gaps.m,
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in suggestions)
              ActionChip(label: Text(s), onPressed: () => onTap(s)),
          ],
        ),
        Gaps.xl,
        Text(
          'Search covers lecture titles, places, dates, scriptures and topics — '
          'everything the source filenames record.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}
