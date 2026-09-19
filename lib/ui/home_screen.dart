import 'package:flutter/material.dart';

import '../core/format.dart';
import '../data/app_controller.dart';
import '../data/models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Answers one question on open: "what should I hear now?"
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onOpenSearch,
    required this.onOpenBrowse,
    required this.onOpenLibrary,
    required this.onOpenPlayer,
    required this.onOpenStats,
  });

  final AppController controller;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenBrowse;
  final VoidCallback onOpenLibrary;
  final VoidCallback onOpenPlayer;
  final VoidCallback onOpenStats;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  AppController get c => widget.controller;

  Future<void> _refresh() async {
    await c.refreshLibraryState();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final continueItems = c.continueList;
        final resumeProgress = continueItems.isEmpty ? null : continueItems.first;
        final resumeLecture =
            resumeProgress == null ? null : c.catalog.lecture(resumeProgress.path);

        return RefreshIndicator(
          onRefresh: _refresh,
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                floating: true,
                title: Text(_greeting()),
                actions: [
                  IconButton(
                    tooltip: 'Search',
                    onPressed: widget.onOpenSearch,
                    icon: const Icon(Icons.search),
                  ),
                ],
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Text(
                    fmtLongDate(DateTime.now()),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              if (resumeLecture != null)
                SliverToBoxAdapter(
                  child: _ContinueCard(
                    controller: c,
                    lecture: resumeLecture,
                    progress: resumeProgress!,
                    queue: [
                      for (final p in continueItems)
                        if (c.catalog.lecture(p.path) != null) c.catalog.lecture(p.path)!,
                    ],
                    onOpenPlayer: widget.onOpenPlayer,
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: _StartCard(
                    controller: c,
                    onBrowse: widget.onOpenBrowse,
                    onPlayed: _refresh,
                  ),
                ),
              SliverToBoxAdapter(
                child: _TodayCard(controller: c, onOpenStats: widget.onOpenStats),
              ),
              if (continueItems.length > 1) ...[
                const SliverToBoxAdapter(
                  child: SectionHeader('Keep going'),
                ),
                SliverList.builder(
                  itemCount: continueItems.length - 1,
                  itemBuilder: (context, i) {
                    final progress = continueItems[i + 1];
                    final lecture = c.catalog.lecture(progress.path);
                    if (lecture == null) return const SizedBox.shrink();
                    return LectureTile(
                      view: LectureView(lecture, progress),
                      isFavorite: c.isFavorite(lecture.path),
                      isDownloaded: c.downloads.isDownloaded(lecture.path),
                      isPlaying: c.current?.path == lecture.path,
                      onTap: () async {
                        await c.play(lecture);
                        widget.onOpenPlayer();
                      },
                      onMore: () => showLectureActions(
                        context,
                        controller: c,
                        lecture: lecture,
                        onChanged: _refresh,
                      ),
                    );
                  },
                ),
              ],
              SliverToBoxAdapter(
                child: SectionHeader(
                  'Hear today',
                  subtitle: 'Chosen from the calendar and what you have been hearing',
                ),
              ),
              SliverToBoxAdapter(child: _Suggestions(controller: c, onChanged: _refresh)),
              if (c.recent.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: SectionHeader(
                    'Recently played',
                    action: 'Library',
                    onAction: widget.onOpenLibrary,
                  ),
                ),
                SliverList.builder(
                  itemCount: c.recent.length.clamp(0, 5),
                  itemBuilder: (context, i) {
                    final progress = c.recent[i];
                    final lecture = c.catalog.lecture(progress.path);
                    if (lecture == null) return const SizedBox.shrink();
                    return LectureTile(
                      dense: true,
                      view: LectureView(lecture, progress),
                      isFavorite: c.isFavorite(lecture.path),
                      isDownloaded: c.downloads.isDownloaded(lecture.path),
                      isPlaying: c.current?.path == lecture.path,
                      onTap: () async {
                        await c.play(lecture);
                        widget.onOpenPlayer();
                      },
                      onMore: () => showLectureActions(
                        context,
                        controller: c,
                        lecture: lecture,
                        onChanged: _refresh,
                      ),
                    );
                  },
                ),
              ],
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 28, 16, 28),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.onOpenBrowse,
                          icon: const Icon(Icons.library_books_outlined, size: 18),
                          label: const Text('Browse'),
                        ),
                      ),
                      Gaps.wM,
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.onOpenLibrary,
                          icon: const Icon(Icons.bookmarks_outlined, size: 18),
                          label: const Text('My library'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        );
      },
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 5) return 'Hare Kṛṣṇa';
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({
    required this.controller,
    required this.lecture,
    required this.progress,
    required this.queue,
    required this.onOpenPlayer,
  });

  final AppController controller;
  final Lecture lecture;
  final Progress progress;
  final List<Lecture> queue;
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final position = Duration(milliseconds: progress.positionMs);
    final total = progress.durationMs > 0
        ? Duration(milliseconds: progress.durationMs)
        : lecture.estimatedDuration;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () async {
            await controller.play(lecture, queue: queue);
            onOpenPlayer();
          },
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CONTINUE LISTENING',
                  style: theme.textTheme.labelSmall?.copyWith(
                    letterSpacing: 1.1,
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Gaps.s,
                Text(
                  lecture.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  lecture.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Gaps.m,
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: progress.fraction),
                ),
                Gaps.s,
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        total > Duration.zero
                            ? '${fmtClock(position)} / ${fmtClock(total)}'
                            : fmtClock(position),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () async {
                        await controller.play(lecture, queue: queue);
                        onOpenPlayer();
                      },
                      icon: const Icon(Icons.play_arrow, size: 20),
                      label: const Text('Continue'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StartCard extends StatelessWidget {
  const _StartCard({
    required this.controller,
    required this.onBrowse,
    required this.onPlayed,
  });

  final AppController controller;
  final VoidCallback onBrowse;
  final VoidCallback onPlayed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Begin hearing',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              Gaps.xs,
              Text(
                '${controller.catalog.describeCoverage()} from ISKCON Desire Tree.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              Gaps.m,
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: onBrowse,
                    icon: const Icon(Icons.explore_outlined, size: 18),
                    label: const Text('Browse lectures'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.controller, required this.onOpenStats});

  final AppController controller;
  final VoidCallback onOpenStats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = controller.stats;
    final goalMinutes = controller.settings.goalMinutes;
    final reached = controller.goalReached;
    final streak = stats.currentStreak;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onOpenStats,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                GoalRing(
                  fraction: goalMinutes > 0 ? controller.goalFraction : 0,
                  size: 62,
                  child: Icon(
                    reached ? Icons.check : Icons.self_improvement,
                    size: 22,
                    color: theme.colorScheme.primary,
                  ),
                ),
                Gaps.wM,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reached ? "Today's hearing complete." : "Today's hearing",
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        goalMinutes > 0
                            ? '${fmtMinutes(stats.todayMs)} of $goalMinutes min'
                            : fmtMinutes(stats.todayMs),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (controller.settings.streakEnabled && streak > 0) ...[
                        const SizedBox(height: 3),
                        Text(
                          streak == 1
                              ? 'Heard on 1 day in a row'
                              : 'Heard on $streak days in a row',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.controller, required this.onChanged});

  final AppController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final suggestions = controller.todaySuggestions();
    if (suggestions.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Column(
      children: [
        for (final s in suggestions)
          ListTile(
            leading: Icon(
              s.reason.startsWith('Spoken')
                  ? Icons.event_outlined
                  : s.reason.startsWith('More')
                      ? Icons.auto_awesome_outlined
                      : Icons.timer_outlined,
              size: 20,
            ),
            title: Text(
              s.lecture.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
            ),
            subtitle: Text(
              '${s.reason} · ${s.lecture.subtitle}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => controller.play(s.lecture),
            trailing: IconButton(
              icon: const Icon(Icons.more_vert, size: 20),
              onPressed: () => showLectureActions(
                context,
                controller: controller,
                lecture: s.lecture,
                onChanged: onChanged,
              ),
            ),
          ),
      ],
    );
  }
}
